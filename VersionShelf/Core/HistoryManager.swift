import Foundation

/// Responsible for moving files into and out of the `.versions` history directory.
final class HistoryManager {

    private let fm = FileManager.default

    // MARK: - Move to history

    /// Moves `fileURL` into the history directory for `logicalKey` inside `folder`.
    /// Returns the destination URL on success.
    @discardableResult
    func archiveFile(_ fileURL: URL, logicalKey: String, in folder: ManagedFolder) throws -> URL {
        let historyDir = historyDirectory(for: logicalKey, in: folder)
        try fm.createDirectory(at: historyDir, withIntermediateDirectories: true)

        let timestamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let destName = "\(timestamp)_\(fileURL.lastPathComponent)"
        let destURL = historyDir.appendingPathComponent(destName)

        try fm.moveItem(at: fileURL, to: destURL)
        return destURL
    }

    // MARK: - Restore from history

    /// Moves a history file back to the top-level of `folder`, replacing the current latest.
    func restoreFile(_ historyURL: URL, logicalKey: String, in folder: ManagedFolder,
                     currentLatest: URL?) throws {
        // Archive current latest first (if it exists)
        if let current = currentLatest, fm.fileExists(atPath: current.path) {
            try archiveFile(current, logicalKey: logicalKey, in: folder)
        }

        // Derive the original filename by stripping the timestamp prefix
        let originalName = originalFilename(from: historyURL.lastPathComponent)
        let destURL = folder.url.appendingPathComponent(originalName)

        // If a file with that name already exists at the destination, remove it first
        if fm.fileExists(atPath: destURL.path) {
            try fm.removeItem(at: destURL)
        }
        try fm.moveItem(at: historyURL, to: destURL)
    }

    // MARK: - Query history

    /// Returns all archived versions for `logicalKey` inside `folder`, newest first.
    func historyFiles(for logicalKey: String, in folder: ManagedFolder) -> [URL] {
        let dir = historyDirectory(for: logicalKey, in: folder)
        guard let items = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return items.sorted {
            let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return d1 > d2
        }
    }

    // MARK: - Helpers

    /// Safe directory name from a logical key (replace path-unsafe chars with underscores).
    private func groupDirName(for logicalKey: String) -> String {
        logicalKey.components(separatedBy: CharacterSet.alphanumerics.union(.init(charactersIn: "._-")).inverted)
            .joined(separator: "_")
    }

    private func historyDirectory(for logicalKey: String, in folder: ManagedFolder) -> URL {
        folder.historyURL.appendingPathComponent(groupDirName(for: logicalKey))
    }

    /// Strips the `<ISO8601-timestamp>_` prefix added during archiving.
    private func originalFilename(from archivedName: String) -> String {
        // Pattern: 20260101T120000Z_report.pdf  (timestamp is 16–20 chars + underscore)
        let parts = archivedName.split(separator: "_", maxSplits: 1)
        guard parts.count == 2,
              let first = parts.first,
              first.count >= 15 else { return archivedName }
        return String(parts[1])
    }
}
