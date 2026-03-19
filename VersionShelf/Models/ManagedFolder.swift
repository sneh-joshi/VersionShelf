import Foundation

struct ManagedFolder: Identifiable, Codable, Hashable {
    var id: UUID
    var path: String

    init(path: String) {
        self.id = UUID()
        self.path = path
    }

    var url: URL { URL(fileURLWithPath: path) }
    var displayName: String { url.lastPathComponent }

    /// Hidden history directory inside this managed folder
    var historyURL: URL { url.appendingPathComponent(".versions") }
}
