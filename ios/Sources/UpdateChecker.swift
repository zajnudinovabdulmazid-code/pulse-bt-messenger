import Foundation
import UserNotifications

final class UpdateChecker: ObservableObject {
    @Published var availableVersion: String?
    @Published var releaseURL: URL?
    @Published var globalTakenUsernames: Set<String> = ["pulse", "pulse_official", "admin", "support", "official"]
    @Published var verifiedUsernames: Set<String> = ["pulse", "pulse_creator"]

    private let repoAPI = URL(string: "https://api.github.com/repos/zajnudinovabdulmazid-code/pulse-bt-messenger/releases/latest")!
    private let supabaseUsernamesURL = URL(string: "https://phvqoixzewccnfpovhtz.supabase.co/rest/v1/usernames")!
    private let supabaseAnnouncementsURL = URL(string: "https://phvqoixzewccnfpovhtz.supabase.co/rest/v1/announcements")!
    private let supabaseAnonKey = "sb_publishable_0vhAeE003BLnS9xK84cAaA_-t_Ykg5M"

    private var pollTimer: Timer?
    private var heartbeatTimer: Timer?
    private var wsTask: URLSessionWebSocketTask?

    func startPolling(myUsernameProvider: @escaping () -> String, onAnnouncement: @escaping (String, String) -> Void) {
        checkSilently(myUsername: myUsernameProvider(), onAnnouncement: onAnnouncement)
        connectRealtime(myUsernameProvider: myUsernameProvider, onAnnouncement: onAnnouncement)
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            self?.checkAnnouncements(myUsername: myUsernameProvider(), onAnnouncement: onAnnouncement)
            self?.fetchGlobalUsernames()
        }
    }

    private func connectRealtime(myUsernameProvider: @escaping () -> String, onAnnouncement: @escaping (String, String) -> Void) {
        wsTask?.cancel(with: .goingAway, reason: nil)
        guard let url = URL(string: "wss://phvqoixzewccnfpovhtz.supabase.co/realtime/v1/websocket?apikey=\(supabaseAnonKey)&vsn=1.0.0") else { return }
        let task = URLSession.shared.webSocketTask(with: url)
        self.wsTask = task
        task.resume()

        // Join realtime channel for INSERTs on public.announcements
        let joinPayload: [String: Any] = [
            "topic": "realtime:public:announcements",
            "event": "phx_join",
            "payload": [
                "config": [
                    "postgres_changes": [
                        ["event": "INSERT", "schema": "public", "table": "announcements"]
                    ]
                ]
            ],
            "ref": "1"
        ]
        if let data = try? JSONSerialization.data(withJSONObject: joinPayload),
           let str = String(data: data, encoding: .utf8) {
            task.send(.string(str)) { _ in }
        }

        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 25, repeats: true) { [weak self] _ in
            let hb = "{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"hb\"}"
            self?.wsTask?.send(.string(hb)) { _ in }
        }

        listenRealtime(myUsernameProvider: myUsernameProvider, onAnnouncement: onAnnouncement)
    }

    private func listenRealtime(myUsernameProvider: @escaping () -> String, onAnnouncement: @escaping (String, String) -> Void) {
        wsTask?.receive { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let message):
                if case .string(let text) = message,
                   let data = text.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let event = json["event"] as? String, event == "postgres_changes",
                   let payload = json["payload"] as? [String: Any],
                   let inner = payload["data"] as? [String: Any],
                   let record = inner["record"] as? [String: Any],
                   let id = record["id"] as? String,
                   let body = record["text"] as? String {
                    let cleanMyUser = myUsernameProvider().trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
                    let target = (record["target_username"] as? String)?.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased() ?? ""
                    if target.isEmpty || target == cleanMyUser {
                        var seen = Set(UserDefaults.standard.stringArray(forKey: "pulse_seen_announcements") ?? [])
                        if !seen.contains(id) {
                            seen.insert(id)
                            UserDefaults.standard.set(Array(seen), forKey: "pulse_seen_announcements")
                            DispatchQueue.main.async {
                                onAnnouncement(id, body)
                            }
                        }
                    }
                }
                self.listenRealtime(myUsernameProvider: myUsernameProvider, onAnnouncement: onAnnouncement)
            case .failure:
                // Reconnect silently after 5s
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                    self.connectRealtime(myUsernameProvider: myUsernameProvider, onAnnouncement: onAnnouncement)
                }
            }
        }
    }

    func checkSilently(myUsername: String = "", onAnnouncement: ((String, String) -> Void)? = nil) {
        checkRelease()
        fetchGlobalUsernames()
        if let handler = onAnnouncement {
            checkAnnouncements(myUsername: myUsername, onAnnouncement: handler)
        }
    }

    func fetchGlobalUsernames() {
        var comps = URLComponents(url: supabaseUsernamesURL, resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "select", value: "username,verified")]
        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 8
        req.setValue(supabaseAnonKey, forHTTPHeaderField: "apikey")

        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return
            }
            var combined = Set<String>(["pulse", "pulse_official", "admin", "support", "official"])
            var verified = Set<String>(["pulse", "pulse_creator"])
            for row in list {
                if let u = row["username"] as? String {
                    let lower = u.lowercased()
                    combined.insert(lower)
                    if (row["verified"] as? Bool) == true {
                        verified.insert(lower)
                    }
                }
            }
            DispatchQueue.main.async {
                self?.globalTakenUsernames = combined
                self?.verifiedUsernames = verified
            }
        }.resume()
    }

    func claimUsername(_ rawUsername: String, deviceId: String) {
        let clean = rawUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        guard clean.count >= 4, clean != "pulse",
              clean.range(of: "^[a-z0-9_]+$", options: .regularExpression) != nil else { return }
        var req = URLRequest(url: supabaseUsernamesURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 8
        req.setValue(supabaseAnonKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("resolution=ignore-duplicates", forHTTPHeaderField: "Prefer")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["username": clean, "device_id": deviceId])
        URLSession.shared.dataTask(with: req) { [weak self] _, _, _ in
            self?.fetchGlobalUsernames()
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

    private func checkAnnouncements(myUsername: String, onAnnouncement: @escaping (String, String) -> Void) {
        var comps = URLComponents(url: supabaseAnnouncementsURL, resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "select", value: "id,text,target_username"),
            URLQueryItem(name: "order", value: "created_at.asc")
        ]
        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue(supabaseAnonKey, forHTTPHeaderField: "apikey")

        let cleanMyUser = myUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()

        URLSession.shared.dataTask(with: req) { data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return
            }

            var seen = Set(UserDefaults.standard.stringArray(forKey: "pulse_seen_announcements") ?? [])
            var updated = false
            for item in list {
                guard let id = item["id"] as? String,
                      let text = item["text"] as? String,
                      !seen.contains(id) else { continue }
                if let target = item["target_username"] as? String, !target.isEmpty {
                    if target.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased() != cleanMyUser {
                        continue
                    }
                }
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
