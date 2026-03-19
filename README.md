# VersionShelf

> A macOS menu bar utility that automatically keeps your folders clean by shelving older file versions — keeping only the latest visible with a clean filename.

When macOS duplicates a file, it creates clutter like `report.pdf`, `report (1).pdf`, `report (2).pdf`. VersionShelf detects these groups, keeps only the newest version under the clean name, and quietly moves the rest into a hidden `.versions/` folder — so your Downloads and Documents stay tidy without losing anything.

---

## Features

- 🗂 **Menu bar app** — lives in your menu bar, no Dock icon
- 👁 **Real-time watching** — uses FSEvents to detect new files instantly
- 🧹 **Auto-clean** — oldest versions hidden, latest kept under the clean filename
- 🕰 **Full history** — nothing is ever deleted; all versions preserved in `.versions/`
- ➕ **Multiple folders** — watch as many folders as you want
- ⏸ **Toggle on/off** — pause versioning without removing your folders

---

## Requirements

- macOS 13.0 (Ventura) or later
- Xcode Command Line Tools (`xcode-select --install`)

No Xcode.app required.

---

## Installation

### Build from source

```bash
git clone https://github.com/your-username/VersionShelf.git
cd VersionShelf
bash build.sh
open build/VersionShelf.app
```

The app icon (`⊞`) will appear in your menu bar.

To have it launch at login, right-click the menu bar icon and add it to Login Items, or drag `build/VersionShelf.app` to your Applications folder and enable it in **System Settings → General → Login Items**.

---

## Usage

1. Click the **⊞** icon in your menu bar
2. Click **Add Folder…** and select a folder to watch
3. VersionShelf immediately scans the folder and shelves any older versions it finds
4. As you work, new duplicates are detected and cleaned up automatically

To view or recover old versions, click **Open History Folder…** — this opens the `.versions/` directory inside the watched folder in Finder.

To stop watching a folder, click the **−** button next to it in the popover.

---

## How It Works

Files are grouped by their **logical name** — the base name with macOS copy suffixes stripped:

| Filename | Logical Group |
|---|---|
| `report.pdf` | `report.pdf` |
| `report (1).pdf` | `report.pdf` |
| `report (2).pdf` | `report.pdf` |
| `report copy.pdf` | `report.pdf` |

The **highest-numbered** file is kept as the latest and renamed to the clean base name. All others are archived to `.versions/<group>/` with a timestamp prefix.

### History layout

```
Downloads/
├── report.pdf                                    ← latest (content of report (2).pdf)
└── .versions/
    └── report.pdf/
        ├── 2026-01-01T12-00-00Z_report.pdf
        ├── 2026-01-02T09-30-00Z_report (1).pdf
        └── 2026-01-02T10-00-00Z_report (2).pdf
```

---

## Project Structure

```
VersionShelf/
├── App/
│   ├── VersionShelfApp.swift       — @main entry, MenuBarExtra scene
│   └── AppCoordinator.swift        — Orchestrates watcher + versioning logic
├── Core/
│   ├── ConfigStore.swift           — UserDefaults-backed config (ObservableObject)
│   ├── FolderWatcher.swift         — FSEvents C API wrapper
│   ├── VersionEngine.swift         — Logical key derivation + latest-file selection
│   └── HistoryManager.swift        — File archiving to .versions/
├── Models/
│   └── ManagedFolder.swift         — Codable model for a watched folder
└── Views/
    └── MenuBarContentView.swift    — Popover UI
```

Built with **Swift + SwiftUI**, using the FSEvents C API for folder watching. No third-party dependencies.

---

## Privacy & Security

- **No sandbox** — direct file system access required for FSEvents and file moves
- **No network access** — entirely local, no telemetry
- **No deletion** — files are only ever *moved* to `.versions/`, never permanently deleted
- You grant access to specific folders via the OS folder picker; nothing else is touched

---

## License

MIT
