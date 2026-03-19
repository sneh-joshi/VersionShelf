import SwiftUI
import AppKit

/// Central coordinator: owns the watcher, version engine state, and history manager.
/// Injected into the SwiftUI environment as an ObservableObject.
final class AppCoordinator: ObservableObject {

    static let shared = AppCoordinator()

    private let config = ConfigStore.shared
    private let historyManager = HistoryManager()
    private let processingQueue = DispatchQueue(label: "sh.versionshelf.processing", qos: .utility)
    private var watcher: FolderWatcher?

    /// logicalKey → latest URL, keyed by managed folder path
    private var latestMap: [String: [String: URL]] = [:]

    private init() {
        // Watcher is created after init completes to safely capture `self`
        DispatchQueue.main.async { [weak self] in
            self?.startWatcher()
            self?.rebuildState()
            self?.observeConfigChanges()
        }
    }

    // MARK: - Setup

    private func startWatcher() {
        let w = FolderWatcher { [weak self] changedURLs in
            self?.processingQueue.async {
                self?.handleFSEvents(changedURLs)
            }
        }
        watcher = w
        w.start(watching: config.managedFolders.map(\.path))
    }

    private func observeConfigChanges() {
        // Restart watcher whenever the folder list changes
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.rebuildState()
            self?.restartWatcher()
        }
    }

    private func restartWatcher() {
        let paths = config.managedFolders.map(\.path)
        watcher?.restart(watching: paths)
    }

    // MARK: - State rebuild (called on launch and after config changes)

    func rebuildState() {
        processingQueue.async { [weak self] in
            self?.performRebuild()
        }
    }

    private func performRebuild() {
        var newMap: [String: [String: URL]] = [:]
        for folder in config.managedFolders {
            var folderLatest = VersionEngine.buildLatestMap(for: folder)
            // Archive any pre-existing older versions that should be shelved
            archiveOlderVersions(in: folder, latestMap: &folderLatest)
            newMap[folder.path] = folderLatest
        }
        latestMap = newMap
    }

    /// Scans a folder for files that share a logical key with the latest file,
    /// moves the older ones into .versions, and renames the latest to its clean base name.
    private func archiveOlderVersions(in folder: ManagedFolder, latestMap: inout [String: URL]) {
        guard config.isEnabled else { return }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: folder.url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else { return }

        // Collect files per logical key
        var groups: [String: [URL]] = [:]
        for item in items {
            guard (try? item.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            let key = VersionEngine.logicalKey(for: item)
            groups[key, default: []].append(item)
        }

        for (key, files) in groups where files.count > 1 {
            guard let latest = latestMap[key] else { continue }

            // Archive all non-latest files
            for file in files where file.standardizedFileURL != latest.standardizedFileURL {
                do {
                    try historyManager.archiveFile(file, logicalKey: key, in: folder)
                    print("[VersionShelf] Archived older version: \(file.lastPathComponent)")
                } catch {
                    print("[VersionShelf] Failed to archive \(file.lastPathComponent): \(error)")
                }
            }

            // Rename the latest to the clean base name (preserving original case)
            let cleanName = VersionEngine.cleanName(for: latest)
            let cleanURL = folder.url.appendingPathComponent(cleanName)
            if latest.lastPathComponent != cleanName {
                do {
                    if fm.fileExists(atPath: cleanURL.path) && cleanURL.standardizedFileURL != latest.standardizedFileURL {
                        try fm.removeItem(at: cleanURL)
                    }
                    try fm.moveItem(at: latest, to: cleanURL)
                    latestMap[key] = cleanURL
                    print("[VersionShelf] Renamed \(latest.lastPathComponent) -> \(cleanName)")
                } catch {
                    print("[VersionShelf] Failed to rename \(latest.lastPathComponent): \(error)")
                }
            }
        }
    }

    // MARK: - FSEvents handler

    private func handleFSEvents(_ changedURLs: [URL]) {
        guard config.isEnabled else { return }

        // Group events by their parent folder
        for folder in config.managedFolders {
            let relevant = changedURLs.filter {
                $0.deletingLastPathComponent().standardizedFileURL.path == folder.url.standardizedFileURL.path
            }
            for url in relevant {
                handleFileEvent(url: url, in: folder)
            }
        }
    }

    private func handleFileEvent(url: URL, in folder: ManagedFolder) {
        let fm = FileManager.default

        // Skip directories and hidden files (including .versions itself)
        guard !url.lastPathComponent.hasPrefix(".") else { return }
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return }

        let key = VersionEngine.logicalKey(for: url)
        var folderMap = latestMap[folder.path] ?? [:]

        if let existingLatest = folderMap[key] {
            // A new version of an existing file appeared
            // Make sure it's actually a different file (not the same one triggering a modify event)
            guard existingLatest.standardizedFileURL != url.standardizedFileURL else { return }
            guard fm.fileExists(atPath: url.path) else {
                // File was deleted – remove from map
                if folderMap[key]?.lastPathComponent == url.lastPathComponent {
                    folderMap.removeValue(forKey: key)
                    latestMap[folder.path] = folderMap
                }
                return
            }

            do {
                try historyManager.archiveFile(existingLatest, logicalKey: key, in: folder)
                // Rename the new file to the clean base name (preserving case)
                let cleanName = VersionEngine.cleanName(for: url)
                let cleanURL = folder.url.appendingPathComponent(cleanName)
                if url.lastPathComponent != cleanName {
                    if fm.fileExists(atPath: cleanURL.path) && cleanURL.standardizedFileURL != url.standardizedFileURL {
                        try fm.removeItem(at: cleanURL)
                    }
                    try fm.moveItem(at: url, to: cleanURL)
                    folderMap[key] = cleanURL
                } else {
                    folderMap[key] = url
                }
                latestMap[folder.path] = folderMap
            } catch {
                print("[VersionShelf] Failed to archive \(existingLatest.lastPathComponent): \(error)")
            }
        } else {
            // First file for this logical group – just track it
            if fm.fileExists(atPath: url.path) {
                folderMap[key] = url
                latestMap[folder.path] = folderMap
            }
        }
    }

    // MARK: - Public helpers for UI

    func openHistory(for folder: ManagedFolder) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: folder.historyURL.path) {
            try? fm.createDirectory(at: folder.historyURL, withIntermediateDirectories: true)
        }
        NSWorkspace.shared.open(folder.historyURL)
    }
}
