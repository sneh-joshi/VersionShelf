import SwiftUI

@main
struct VersionShelfApp: App {

    @StateObject private var config = ConfigStore.shared
    @StateObject private var coordinator = AppCoordinator.shared

    var body: some Scene {
        MenuBarExtra("VersionShelf", systemImage: "tray.2.fill") {
            MenuBarContentView()
                .environmentObject(config)
                .environmentObject(coordinator)
        }
        .menuBarExtraStyle(.window)
    }
}
