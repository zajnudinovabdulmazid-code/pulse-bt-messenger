import Foundation
import UserNotifications

final class UpdateChecker: ObservableObject {
    @Published var availableVersion: String?
    @Published var releaseURL: URL?

    private let repoAPI = URL(string: "https://api.github.com/repos/zajnudinovabdulmazid-code/pulse-bt-messenger/releases/latest")!

    func checkSilently() {
        var req = URLRequest(url: repoAPI)
        req.timeoutInterval = 6
        req.setValue("Pulse-iOS", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let htmlUrl = json["html_url"] as? String,
                  let url = URL(string: htmlUrl) else {
                // Offline or unreachable -> stay completely silent
                return
            }

            let current = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
            if Self.isNewer(remote: tag, current: current) {
                DispatchQueue.main.async {
                    self?.availableVersion = tag
                    self?.releaseURL = url
                    self?.notifyUpdate(version: tag)
                }
            }
        }.resume()
    }

    private func notifyUpdate(version: String) {
        let content = UNMutableNotificationContent()
        content.title = "Pulse ✓"
        content.body = "Доступно обновление \(version)"
        content.sound = .default
        let req = UNNotificationRequest(identifier: "pulse_update_\(version)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    static func isNewer(remote: String, current: String) -> Bool {
        let r = remote.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").compactMap { Int($0) }
        let c = current.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").compactMap { Int($0) }
        let count = max(r.count, c.count)
        for i in 0..<count {
            let rv = i < r.count ? r[i] : 0
            let cv = i < c.count ? c[i] : 0
            if rv != cv { return rv > cv }
        }
        return false
    }
}
