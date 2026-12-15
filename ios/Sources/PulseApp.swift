import SwiftUI

@main
struct PulseApp: App {
    @StateObject private var mesh = MeshManager()
    @StateObject private var updater = UpdateChecker()
    @StateObject private var auth = AuthManager()

    var body: some Scene {
        WindowGroup {
            Group {
                if auth.isAuthenticated || auth.isOfflineGuest {
                    RootView()
                } else {
                    AuthView()
                }
            }
            .environmentObject(mesh)
            .environmentObject(updater)
            .environmentObject(auth)
            .onAppear {
                updater.startPolling(myUsernameProvider: { mesh.myUsername }) { id, text in
                    mesh.deliverOfficialAnnouncement(id: id, text: text)
                }
            }
        }
    }
}
