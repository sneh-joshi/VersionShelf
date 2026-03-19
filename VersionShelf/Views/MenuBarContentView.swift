import SwiftUI

struct MenuBarContentView: View {
    @EnvironmentObject var config: ConfigStore
    @EnvironmentObject var coordinator: AppCoordinator
    @State private var isPickingFolder = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ── Header ────────────────────────────────────────────────────────
            HStack {
                Image(systemName: "tray.2.fill")
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text("VersionShelf")
                        .font(.headline)
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $config.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .help(config.isEnabled ? "Disable versioning" : "Enable versioning")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            // ── Folder list ───────────────────────────────────────────────────
            if config.managedFolders.isEmpty {
                Text("No folders managed yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(config.managedFolders) { folder in
                            FolderRow(folder: folder, onRemove: {
                                config.removeFolder(id: folder.id)
                                coordinator.rebuildState()
                            })
                            .environmentObject(coordinator)
                        }
                    }
                }
                .frame(maxHeight: 160)
            }

            Divider()

            // ── Actions ───────────────────────────────────────────────────────
            VStack(spacing: 4) {
                MenuBarButton(label: isPickingFolder ? "Choosing…" : "Add Folder…",
                              icon: "folder.badge.plus") {
                    pickFolderViaOsascript()
                }
                .disabled(isPickingFolder)

                MenuBarButton(label: "Open History Folder…", icon: "clock.arrow.circlepath") {
                    openHistory()
                }
                Divider().padding(.vertical, 2)
                MenuBarButton(label: "Quit VersionShelf", icon: "power", role: .destructive) {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
        }
        .frame(width: 280)
    }

    private var statusText: String {
        guard config.isEnabled else { return "Paused" }
        let n = config.managedFolders.count
        return n == 0 ? "No folders selected" : "Managing \(n) folder\(n == 1 ? "" : "s")"
    }

    private func openHistory() {
        if let first = config.managedFolders.first {
            coordinator.openHistory(for: first)
        }
    }

    /// Uses osascript to show a native folder picker in a separate process,
    /// bypassing LSUIElement / macOS 26 NSOpenPanel limitations.
    private func pickFolderViaOsascript() {
        isPickingFolder = true
        DispatchQueue.global(qos: .userInitiated).async {
            let script = """
            set chosenFolder to choose folder with prompt "Select a folder for VersionShelf to watch"
            return POSIX path of chosenFolder
            """
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice

            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                DispatchQueue.main.async { isPickingFolder = false }
                return
            }

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            DispatchQueue.main.async {
                isPickingFolder = false
                guard !output.isEmpty, process.terminationStatus == 0 else { return }
                let path = output.hasSuffix("/") ? String(output.dropLast()) : output
                let folder = ManagedFolder(path: path)
                if !config.managedFolders.contains(where: { $0.path == path }) {
                    config.addFolder(folder)
                    coordinator.rebuildState()
                }
            }
        }
    }
}

// MARK: - Subviews

private struct FolderRow: View {
    @EnvironmentObject var coordinator: AppCoordinator
    let folder: ManagedFolder
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "folder.fill")
                .foregroundStyle(Color.accentColor)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(folder.displayName)
                    .font(.callout)
                    .lineLimit(1)
                Text(folder.path)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button {
                coordinator.openHistory(for: folder)
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .help("Open history")

            Button(role: .destructive) {
                onRemove()
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .help("Remove folder")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

private struct MenuBarButton: View {
    let label: String
    let icon: String
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Label(label, systemImage: icon)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.primary.opacity(0.001))
        )
        .foregroundStyle(role == .destructive ? .red : .primary)
    }
}
