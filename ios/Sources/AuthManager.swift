import Foundation
import CryptoKit

final class AuthManager: ObservableObject {
    @Published var isAuthenticated: Bool = false
    @Published var isOfflineGuest: Bool = false
    @Published var email: String = ""
    @Published var statusMessage: String = ""
    @Published var isLoading: Bool = false

    private let baseURL = "http://89.127.220.58:8080"

    init() {
        if let token = KeychainHelper.load(key: "pulse_jwt"), !token.isEmpty {
            self.isAuthenticated = true
            self.email = KeychainHelper.load(key: "pulse_email") ?? ""
        }
    }

    var token: String? {
        KeychainHelper.load(key: "pulse_jwt")
    }

    func continueOffline() {
        isOfflineGuest = true
    }

    func logout() {
        KeychainHelper.delete(key: "pulse_jwt")
        KeychainHelper.delete(key: "pulse_email")
        KeychainHelper.delete(key: "pulse_backup_secret")
        isAuthenticated = false
        isOfflineGuest = false
        email = ""
    }

    func sendVerificationCode(email: String, onSent: (() -> Void)? = nil) {
        isLoading = true
        statusMessage = ""
        var req = URLRequest(url: URL(string: "\(baseURL)/api/send-code")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["email": email])
        URLSession.shared.dataTask(with: req) { [weak self] data, _, err in
            DispatchQueue.main.async {
                self?.isLoading = false
                if err != nil {
                    self?.statusMessage = "Нет связи с сервером"
                    return
                }
                if let data = data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let errText = json["error"] as? String {
                    self?.statusMessage = errText
                } else {
                    self?.statusMessage = ""
                    onSent?()
                }
            }
        }.resume()
    }

    func register(email: String, password: String, code: String, username: String, displayName: String, publicKey: String, onSuccess: @escaping (String, String, String, String) -> Void) {
        isLoading = true
        statusMessage = ""
        var req = URLRequest(url: URL(string: "\(baseURL)/api/register")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "email": email,
            "password": password,
            "code": code,
            "username": username,
            "display_name": displayName,
            "public_key": publicKey
        ])

        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            DispatchQueue.main.async {
                self?.isLoading = false
                guard err == nil, let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    self?.statusMessage = "Нет связи с сервером Pulse"
                    return
                }
                if let errText = json["error"] as? String {
                    self?.statusMessage = errText
                    return
                }
                if let tok = json["token"] as? String, let u = json["user"] as? [String: Any] {
                    KeychainHelper.save(tok, key: "pulse_jwt")
                    KeychainHelper.save(email, key: "pulse_email")
                    KeychainHelper.save(password, key: "pulse_backup_secret")
                    self?.email = email
                    self?.isAuthenticated = true
                    onSuccess(
                        u["username"] as? String ?? username,
                        u["display_name"] as? String ?? displayName,
                        u["bio"] as? String ?? "",
                        u["avatar"] as? String ?? "⚡️"
                    )
                }
            }
        }.resume()
    }

    func login(email: String, password: String, publicKey: String, onSuccess: @escaping (String, String, String, String) -> Void) {
        isLoading = true
        statusMessage = ""
        var req = URLRequest(url: URL(string: "\(baseURL)/api/login")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "email": email,
            "password": password,
            "public_key": publicKey
        ])

        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            DispatchQueue.main.async {
                self?.isLoading = false
                guard err == nil, let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    self?.statusMessage = "Нет связи с сервером Pulse"
                    return
                }
                if let errText = json["error"] as? String {
                    self?.statusMessage = errText
                    return
                }
                if let tok = json["token"] as? String, let u = json["user"] as? [String: Any] {
                    KeychainHelper.save(tok, key: "pulse_jwt")
                    KeychainHelper.save(email, key: "pulse_email")
                    KeychainHelper.save(password, key: "pulse_backup_secret")
                    self?.email = email
                    self?.isAuthenticated = true
                    onSuccess(
                        u["username"] as? String ?? "",
                        u["display_name"] as? String ?? "",
                        u["bio"] as? String ?? "",
                        u["avatar"] as? String ?? "⚡️"
                    )
                }
            }
        }.resume()
    }

    func syncProfile(username: String, displayName: String, bio: String, avatar: String, avatarPhotoBase64: String? = nil, onTokenUpdated: ((String) -> Void)? = nil) {
        guard let tok = token else { return }
        var req = URLRequest(url: URL(string: "\(baseURL)/api/profile")!)
        req.httpMethod = "PUT"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
        var payload: [String: Any] = [
            "username": username,
            "display_name": displayName,
            "bio": bio,
            "avatar": avatar
        ]
        if let photo = avatarPhotoBase64 {
            payload["avatar_photo"] = photo
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            DispatchQueue.main.async {
                if let err = json["error"] as? String {
                    self?.statusMessage = err
                } else if let newTok = json["token"] as? String {
                    KeychainHelper.save(newTok, key: "pulse_jwt")
                    onTokenUpdated?(newTok)
                }
            }
        }.resume()
    }

    /// Zero-Knowledge encrypted backup: encrypts history on device with AES-256-GCM derived from user's password
    func uploadEncryptedBackup(historyData: Data) {
        guard let tok = token, let secret = KeychainHelper.load(key: "pulse_backup_secret") else {
            statusMessage = "Войдите в аккаунт для облачного бэкапа"
            return
        }
        let key = SymmetricKey(data: SHA256.hash(data: Data("PulseZKBackup:\(email):\(secret)".utf8)))
        guard let sealed = try? AES.GCM.seal(historyData, using: key),
              let combined = sealed.combined else { return }

        var req = URLRequest(url: URL(string: "\(baseURL)/api/backup")!)
        req.httpMethod = "PUT"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "encrypted_blob": combined.base64EncodedString()
        ])

        URLSession.shared.dataTask(with: req) { [weak self] _, resp, _ in
            DispatchQueue.main.async {
                if let http = resp as? HTTPURLResponse, http.statusCode == 200 {
                    self?.statusMessage = "✓ Зашифрованный бэкап сохранён"
                } else {
                    self?.statusMessage = "Ошибка загрузки бэкапа"
                }
            }
        }.resume()
    }

    func restoreEncryptedBackup(onRestored: @escaping (Data) -> Void) {
        guard let tok = token, let secret = KeychainHelper.load(key: "pulse_backup_secret") else {
            statusMessage = "Войдите в аккаунт для восстановления"
            return
        }
        var req = URLRequest(url: URL(string: "\(baseURL)/api/backup")!)
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")

        URLSession.shared.dataTask(with: req) { [weak self] data, resp, _ in
            DispatchQueue.main.async {
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let b64 = json["encrypted_blob"] as? String,
                      let combined = Data(base64Encoded: b64) else {
                    self?.statusMessage = "Бэкап не найден на сервере"
                    return
                }
                let key = SymmetricKey(data: SHA256.hash(data: Data("PulseZKBackup:\(self?.email ?? ""):\(secret)".utf8)))
                if let box = try? AES.GCM.SealedBox(combined: combined),
                   let plain = try? AES.GCM.open(box, using: key) {
                    onRestored(plain)
                    self?.statusMessage = "✓ Чаты и медиа восстановлены!"
                } else {
                    self?.statusMessage = "Не удалось расшифровать бэкап"
                }
            }
        }.resume()
    }
}
