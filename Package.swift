// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VersionShelf",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "VersionShelf",
            path: "VersionShelf",
            exclude: [
                "Info.plist",
                "VersionShelf.entitlements",
                "Assets.xcassets"
            ],
            linkerSettings: [
                .linkedFramework("CoreServices"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Combine")
            ]
        )
    ]
)
