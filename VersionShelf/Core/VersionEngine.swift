import Foundation

/// Derives a canonical "logical key" from a filename so that
/// `report.pdf`, `report (1).pdf`, `report (2).pdf`, and `report copy.pdf`
/// all map to the same group key `report.pdf`.
enum VersionEngine {

    // Patterns to strip from the base name (order matters – most specific first).
    private static let suffixPatterns: [NSRegularExpression] = {
        let patterns = [
            #"\s+\(\d+\)$"#,       // " (1)", " (12)", …
            #"\s+copy(\s+\d+)?$"#, // " copy", " copy 2", …
        ]
        return patterns.compactMap { try? NSRegularExpression(pattern: $0) }
    }()

    private static let versionNumberRegex: NSRegularExpression? =
        try? NSRegularExpression(pattern: #"\s+\((\d+)\)$"#)

    private static let copyNumberRegex: NSRegularExpression? =
        try? NSRegularExpression(pattern: #"\s+copy(?:\s+(\d+))?$"#)

    /// Returns the logical key for a file URL, e.g. "report.pdf" for "report (3).pdf".
    static func logicalKey(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        var base = url.deletingPathExtension().lastPathComponent

        for regex in suffixPatterns {
            let range = NSRange(base.startIndex..., in: base)
            base = regex.stringByReplacingMatches(in: base, range: range, withTemplate: "")
        }

        base = base.trimmingCharacters(in: .whitespaces).lowercased()
        return ext.isEmpty ? base : "\(base).\(ext)"
    }

    /// Returns the clean display name preserving original case,
    /// e.g. "Posture Analyzer.html" from "Posture Analyzer (4).html".
    static func cleanName(for url: URL) -> String {
        let ext = url.pathExtension
        var base = url.deletingPathExtension().lastPathComponent

        for regex in suffixPatterns {
            let range = NSRange(base.startIndex..., in: base)
            base = regex.stringByReplacingMatches(in: base, range: range, withTemplate: "")
        }

        base = base.trimmingCharacters(in: .whitespaces)
        return ext.isEmpty ? base : "\(base).\(ext)"
    }

    /// Extracts version number from a filename: "report (3).pdf" → 3, "report copy 2.pdf" → 2,
    /// "report.pdf" → 0 (base version). Higher number = newer version.
    static func versionNumber(for url: URL) -> Int {
        let base = url.deletingPathExtension().lastPathComponent
        let range = NSRange(base.startIndex..., in: base)

        if let regex = versionNumberRegex,
           let match = regex.firstMatch(in: base, range: range),
           match.numberOfRanges > 1,
           let numRange = Range(match.range(at: 1), in: base),
           let num = Int(base[numRange]) {
            return num
        }

        if let regex = copyNumberRegex,
           let match = regex.firstMatch(in: base, range: range) {
            if match.numberOfRanges > 1,
               let numRange = Range(match.range(at: 1), in: base),
               let num = Int(base[numRange]) {
                return num
            }
            return 1 // " copy" without a number is version 1
        }

        return 0 // base file
    }

    /// Scans a folder's top-level contents and builds an in-memory map of
    /// logicalKey → latest URL. "Latest" = highest version number, then newest mod date.
    static func buildLatestMap(for folder: ManagedFolder) -> [String: URL] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: folder.url,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else { return [:] }

        var map: [String: URL] = [:]
        for item in items {
            guard (try? item.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            let key = logicalKey(for: item)
            if let existing = map[key] {
                if isNewer(item, than: existing) {
                    map[key] = item
                }
            } else {
                map[key] = item
            }
        }
        return map
    }

    /// Compare two files: higher version number wins, then newer modification date.
    private static func isNewer(_ a: URL, than b: URL) -> Bool {
        let vA = versionNumber(for: a)
        let vB = versionNumber(for: b)
        if vA != vB { return vA > vB }
        let dA = (try? a.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        let dB = (try? b.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        return dA > dB
    }
}
