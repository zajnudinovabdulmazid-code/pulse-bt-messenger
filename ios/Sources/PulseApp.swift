import SwiftUI

@main
struct PulseApp: App {
    @StateObject private var mesh = MeshManager()
    @StateObject private var updater = UpdateChecker()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(mesh)
                .environmentObject(updater)
                .onAppear {
                    updater.startPolling(myUsernameProvider: { mesh.myUsername }) { id, text in
                        mesh.deliverOfficialAnnouncement(id: id, text: text)
                    }
                }
        }
    }
}
