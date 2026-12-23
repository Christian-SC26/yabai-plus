import Foundation

/// The settings that were changed in the app, next to `yabairc` and applied after it.
///
/// Each line is what comes after `yabai-plus -m config`, such as `window_gap 8` or `--space 2 layout scroll`.
struct SettingsFile {
    static let header = [
        localized("# Changed in the settings of yabai+, and applied after yabairc.", "# Изменено в настройках yabai+, применяется после yabairc."),
        localized("# Remove a line, or this file, to go back to what yabairc says.", "# Удалите строку или весь файл, чтобы вернуться к yabairc."),
    ]

    let url: URL
    private var lines: [String]

    init(url: URL, header: [String] = Self.header) {
        self.url = url
        let text = try? String(contentsOf: url, encoding: .utf8)
        lines = text?.split(separator: "\n").map(String.init) ?? header
    }

    var entries: [(key: String, value: String)] {
        lines.compactMap(Self.entry)
    }

    subscript(key: String) -> String? {
        get {
            entries.last { $0.key == key }?.value
        }
        set {
            let index = lines.firstIndex { Self.entry($0)?.key == key }
            lines.removeAll { Self.entry($0)?.key == key }
            if let newValue {
                lines.insert("\(key) \(newValue)", at: min(index ?? lines.count, lines.count))
            }
        }
    }

    func save() throws {
        // NOTE: the folder can be one of links to files that are kept elsewhere. The file is replaced, and the link stays.
        let target = url.resolvingSymlinksInPath()
        if entries.isEmpty, target == url {
            try? FileManager.default.removeItem(at: url)
            return
        }

        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (lines.joined(separator: "\n") + "\n").write(to: target, atomically: true, encoding: .utf8)
    }

    private static func entry(_ line: String) -> (key: String, value: String)? {
        let words = line.split(whereSeparator: \.isWhitespace)
        guard let value = words.last, words.count > 1, words[0].first != "#" else { return nil }
        return (words.dropLast().joined(separator: " "), String(value))
    }
}
