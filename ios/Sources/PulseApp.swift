import SwiftUI

@main
struct PulseApp: App {
    @StateObject private var mesh = MeshManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(mesh)
        }
    }
}
