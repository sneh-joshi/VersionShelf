import Foundation
import Combine

/// Persists app configuration to UserDefaults and publishes changes to SwiftUI views.
final class ConfigStore: ObservableObject {

    static let shared = ConfigStore()

    private let defaults = UserDefaults.standard
    private enum Keys {
        static let managedFolders = "managedFolders"
        static let isEnabled = "isEnabled"
    }

    @Published var managedFolders: [ManagedFolder] = [] {
        didSet { saveFolders() }
    }

    @Published var isEnabled: Bool = true {
        didSet { defaults.set(isEnabled, forKey: Keys.isEnabled) }
    }

    private init() {
        isEnabled = defaults.object(forKey: Keys.isEnabled) as? Bool ?? true
        loadFolders()
    }

    // MARK: - Persistence

    private func saveFolders() {
        guard let data = try? JSONEncoder().encode(managedFolders) else { return }
        defaults.set(data, forKey: Keys.managedFolders)
    }

    private func loadFolders() {
        guard
            let data = defaults.data(forKey: Keys.managedFolders),
            let folders = try? JSONDecoder().decode([ManagedFolder].self, from: data)
        else { return }
        managedFolders = folders
    }

    // MARK: - Mutation helpers

    func addFolder(_ folder: ManagedFolder) {
        guard !managedFolders.contains(where: { $0.path == folder.path }) else { return }
        managedFolders.append(folder)
    }

    func removeFolder(id: UUID) {
        managedFolders.removeAll { $0.id == id }
    }
}
