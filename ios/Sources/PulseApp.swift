import SwiftUI

@main
struct PulseApp: App {
    @Environment(\.scenePhase) private var scenePhase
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
                updater.checkSilently()
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active && !mesh.myUsername.isEmpty {
                    mesh.onlineRelay.reconnectAndPull()
                }
            }
            .alert(
                "Доступно обновление \(updater.availableVersion ?? "")",
                isPresented: Binding(
                    get: { updater.availableVersion != nil },
                    set: { if !$0 { updater.availableVersion = nil } }
                )
            ) {
                if let url = updater.releaseURL {
                    Button("Скачать") {
                        UIApplication.shared.open(url)
                    }
                }
                Button("Позже", role: .cancel) {}
            } message: {
                Text("Вышла новая версия Pulse на GitHub Releases.")
            }
        }
    }
}
