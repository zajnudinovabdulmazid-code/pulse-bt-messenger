import Foundation

struct RemoteUserProfile: Identifiable, Hashable, Codable {
    var id: String { username }
    let username: String
    let display_name: String
    let bio: String
    let avatar: String
    let avatar_photo: String?
    let verified: Bool
    let is_online: Bool?
    let last_seen: Int64?
    let public_key: String?
    let extra_usernames: [String]?

    var isOnlineNow: Bool { is_online == true }

    var avatarImageData: Data? {
        guard let b64 = avatar_photo, !b64.isEmpty else { return nil }
        return Data(base64Encoded: b64)
    }

    var statusText: String {
        if is_online == true { return "в сети" }
        if let ts = last_seen, ts > 0 {
            let date = Date(timeIntervalSince1970: Double(ts) / 1000.0)
            let diff = Date().timeIntervalSince(date)
            if diff < 60 { return "был(а) только что" }
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "ru_RU")
            if Calendar.current.isDateInToday(date) {
                fmt.dateFormat = "HH:mm"
                return "был(а) сегодня в \(fmt.string(from: date))"
            } else {
                fmt.dateFormat = "d MMM в HH:mm"
                return "был(а) \(fmt.string(from: date))"
            }
        }
        return "был(а) недавно"
    }
}

final class OnlineRelayManager: ObservableObject {
    @Published var isConnected: Bool = false
    @Published var searchResults: [RemoteUserProfile] = []

    private let httpBase = "http://89.127.220.58:8080"
    private let serverURL = URL(string: "ws://89.127.220.58:8080/ws")!
    private var wsTask: URLSessionWebSocketTask?
    private var currentUsername: String = ""
    private var pingTimer: Timer?
    var onMessageReceived: ((String, String, String) -> Void)?
    var onAckReceived: ((String, Bool) -> Void)?

    func connect(username: String, explicitToken: String? = nil) {
        let clean = username.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        let token = explicitToken ?? KeychainHelper.load(key: "pulse_jwt") ?? ""
        guard !clean.isEmpty, !token.isEmpty else { return }
        currentUsername = clean

        wsTask?.cancel(with: .goingAway, reason: nil)
        let task = URLSession.shared.webSocketTask(with: serverURL)
        self.wsTask = task
        task.resume()

        sendJSON(["type": "auth", "token": token])
        listen()
        pullPendingMessages()

        DispatchQueue.main.async {
            self.pingTimer?.invalidate()
            self.pingTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                if self.isConnected {
                    self.wsTask?.sendPing { err in
                        if err != nil {
                            DispatchQueue.main.async {
                                self.isConnected = false
                                self.connect(username: self.currentUsername)
                            }
                        }
                    }
                } else if !self.currentUsername.isEmpty {
                    self.connect(username: self.currentUsername)
                }
            }
        }
    }

    func reconnectAndPull() {
        guard !currentUsername.isEmpty else { return }
        connect(username: currentUsername)
    }

    func pullPendingMessages() {
        guard let token = KeychainHelper.load(key: "pulse_jwt"), !token.isEmpty,
              let url = URL(string: "\(httpBase)/api/messages/pending") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let data = data,
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
            DispatchQueue.main.async {
                for item in arr {
                    if let id = item["id"] as? String,
                       let from = item["from"] as? String,
                       let payload = item["payload"] as? String {
                        self?.onMessageReceived?(id, from, payload)
                    }
                }
            }
        }.resume()
    }

    func searchUsers(query: String) {
        let clean = query.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        guard !clean.isEmpty else {
            DispatchQueue.main.async { self.searchResults = [] }
            return
        }
        guard let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(httpBase)/api/users/search?q=\(encoded)") else { return }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data,
                  let users = try? JSONDecoder().decode([RemoteUserProfile].self, from: data) else { return }
            DispatchQueue.main.async {
                self?.searchResults = users
            }
        }.resume()
    }

    func sendMessage(id: String, toUsername: String, text: String) {
        let target = toUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        guard !target.isEmpty else { return }
        // Reliable HTTP POST /api/messages/send (delivers via WS on server if online, queues in Postgres if offline — never drops!)
        if let token = KeychainHelper.load(key: "pulse_jwt"), !token.isEmpty,
           let url = URL(string: "\(httpBase)/api/messages/send") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.httpBody = try? JSONSerialization.data(withJSONObject: [
                "id": id,
                "to": target,
                "payload": text
            ])
            URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
                if let data = data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let delivered = json["delivered"] as? Bool {
                    DispatchQueue.main.async {
                        self?.onAckReceived?(id, delivered)
                    }
                }
            }.resume()
        } else {
            sendJSON(["type": "msg", "id": id, "to": target, "payload": text])
        }
    }

    private func sendJSON(_ dict: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let str = String(data: data, encoding: .utf8) else { return }
        wsTask?.send(.string(str)) { _ in }
    }

    private func listen() {
        wsTask?.receive { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let message):
                if case .string(let text) = message,
                   let data = text.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let type = json["type"] as? String {
                    DispatchQueue.main.async {
                        switch type {
                        case "auth_ok":
                            self.isConnected = true
                        case "msg":
                            if let id = json["id"] as? String,
                               let from = json["from"] as? String,
                               let payload = json["payload"] as? String {
                                self.onMessageReceived?(id, from, payload)
                            }
                        case "ack":
                            if let id = json["id"] as? String {
                                let delivered = (json["delivered"] as? Bool) ?? false
                                self.onAckReceived?(id, delivered)
                            }
                        default:
                            break
                        }
                    }
                }
                self.listen()
            case .failure:
                DispatchQueue.main.async { self.isConnected = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    if !self.currentUsername.isEmpty {
                        self.connect(username: self.currentUsername)
                    }
                }
            }
        }
    }

    func fetchUserProfile(username: String, completion: @escaping (RemoteUserProfile?) -> Void) {
        let clean = username.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        guard !clean.isEmpty,
              let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(httpBase)/api/user/\(encoded)") else {
            completion(nil)
            return
        }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data,
                  let profile = try? JSONDecoder().decode(RemoteUserProfile.self, from: data) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            DispatchQueue.main.async { completion(profile) }
        }.resume()
    }
}
