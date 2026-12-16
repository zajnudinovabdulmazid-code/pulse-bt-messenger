import Foundation

struct RemoteUserProfile: Identifiable, Hashable, Codable {
    var id: String { username }
    let username: String
    let display_name: String
    let bio: String
    let avatar: String
    let verified: Bool
}

final class OnlineRelayManager: ObservableObject {
    @Published var isConnected: Bool = false
    @Published var searchResults: [RemoteUserProfile] = []

    private let httpBase = "http://89.127.220.58:8080"
    private let serverURL = URL(string: "ws://89.127.220.58:8080/ws")!
    private var wsTask: URLSessionWebSocketTask?
    private var currentUsername: String = ""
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
        if !isConnected, !currentUsername.isEmpty {
            connect(username: currentUsername)
        }
        sendJSON(["type": "msg", "id": id, "to": target, "payload": text])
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
}
