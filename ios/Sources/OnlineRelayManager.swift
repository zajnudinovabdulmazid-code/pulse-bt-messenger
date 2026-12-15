import Foundation

final class OnlineRelayManager: ObservableObject {
    @Published var isConnected: Bool = false

    private let serverURL = URL(string: "ws://89.127.220.58:8080/ws")!
    private var wsTask: URLSessionWebSocketTask?
    private var currentUsername: String = ""
    var onMessageReceived: ((String, String, String) -> Void)? // (id, fromUsername, text)
    var onAckReceived: ((String, Bool) -> Void)?

    func connect(username: String) {
        let clean = username.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        guard !clean.isEmpty else { return }
        currentUsername = clean

        wsTask?.cancel(with: .goingAway, reason: nil)
        let task = URLSession.shared.webSocketTask(with: serverURL)
        self.wsTask = task
        task.resume()

        let token = KeychainHelper.load(key: "pulse_jwt") ?? ""
        guard !token.isEmpty else { return }
        let auth: [String: Any] = ["type": "auth", "token": token]
        sendJSON(auth)
        listen()
    }

    func sendMessage(id: String, toUsername: String, text: String) {
        let target = toUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        guard !target.isEmpty, !currentUsername.isEmpty else { return }
        let msg: [String: Any] = [
            "type": "msg",
            "id": id,
            "to": target,
            "payload": text
        ]
        sendJSON(msg)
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
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                    if !self.currentUsername.isEmpty {
                        self.connect(username: self.currentUsername)
                    }
                }
            }
        }
    }
}
