import Foundation
import UserNotifications

final class UpdateChecker: ObservableObject {
    @Published var availableVersion: String?
    @Published var releaseURL: URL?
    @Published var globalTakenUsernames: Set<String> = ["pulse", "pulse_official", "admin", "support", "official"]

    private let repoAPI = URL(string: "https://api.github.com/repos/zajnudinovabdulmazid-code/pulse-bt-messenger/releases/latest")!
    private let announcementSources: [(URL, String?)] = [
        (URL(string: "https://api.github.com/repos/zajnudinovabdulmazid-code/pulse-bt-messenger/contents/announcements.json")!, "application/vnd.github.raw+json"),
        (URL(string: "https://cdn.jsdelivr.net/gh/zajnudinovabdulmazid-code/pulse-bt-messenger@main/announcements.json")!, nil)
    ]
    private let usernameSources: [(URL, String?)] = [
        (URL(string: "https://api.github.com/repos/zajnudinovabdulmazid-code/pulse-bt-messenger/contents/usernames.json")!, "application/vnd.github.raw+json"),
        (URL(string: "https://cdn.jsdelivr.net/gh/zajnudinovabdulmazid-code/pulse-bt-messenger@main/usernames.json")!, nil)
    ]

    func checkSilently(onAnnouncement: ((String, String) -> Void)? = nil) {
        checkRelease()
        fetchGlobalUsernames()
        if let handler = onAnnouncement {
            checkAnnouncements(onAnnouncement: handler)
        }
    }

    private func fetchGlobalUsernames(index: Int = 0) {
        guard index < usernameSources.count else { return }
        let (url, acceptHeader) = usernameSources[index]
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Pulse-iOS", forHTTPHeaderField: "User-Agent")
        if let accept = acceptHeader { req.setValue(accept, forHTTPHeaderField: "Accept") }

        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                self?.fetchGlobalUsernames(index: index + 1)
                return
            }
            var combined = Set<String>(["pulse", "pulse_official", "admin", "support", "official"])
            if let r = json["reserved"] as? [String] { r.forEach { combined.insert($0.lowercased()) } }
            if let t = json["taken"] as? [String] { t.forEach { combined.insert($0.lowercased()) } }
            DispatchQueue.main.async {
                self?.globalTakenUsernames = combined
            }
        }.resume()
    }

    private func checkRelease() {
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

    private func checkAnnouncements(index: Int = 0, onAnnouncement: @escaping (String, String) -> Void) {
        guard index < announcementSources.count else { return }
        let (url, acceptHeader) = announcementSources[index]
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Pulse-iOS", forHTTPHeaderField: "User-Agent")
        if let accept = acceptHeader {
            req.setValue(accept, forHTTPHeaderField: "Accept")
        }

        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                // Fallback to next mirror (jsDelivr CDN)
                self?.checkAnnouncements(index: index + 1, onAnnouncement: onAnnouncement)
                return
            }

            var seen = Set(UserDefaults.standard.stringArray(forKey: "pulse_seen_announcements") ?? [])
            var updated = false
            for item in list {
                guard let id = item["id"] as? String,
                      let text = item["text"] as? String,
                      !seen.contains(id) else { continue }
                seen.insert(id)
                updated = true
                DispatchQueue.main.async {
                    onAnnouncement(id, text)
                }
            }
            if updated {
                UserDefaults.standard.set(Array(seen), forKey: "pulse_seen_announcements")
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
