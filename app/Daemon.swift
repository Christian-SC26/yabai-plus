import Foundation

/// The window manager, asked over its socket like `yabai-plus -m` does. One message goes after the other.
actor Daemon {
    struct Failure: Error {
        let message: String
    }

    static let shared = Daemon()

    @discardableResult
    func send(_ arguments: [String]) throws -> String {
        let bytes = arguments.flatMap { $0.utf8CString }
        guard let response = app_send_message(bytes, Int32(bytes.count)) else {
            throw Failure(message: localized("yabai+ does not answer.", "yabai+ не отвечает."))
        }
        defer { free(response) }

        // NOTE: each error starts with this character, and can come after other output.
        let parts = String(cString: response).split(separator: "\u{07}", maxSplits: 1, omittingEmptySubsequences: false)
        if parts.count > 1 {
            throw Failure(message: parts[1].trimmingCharacters(in: .whitespacesAndNewlines))
        }

        return parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Sends one after the other until one of them works.
    @discardableResult
    func sendFirst(of commands: [[String]]) -> Bool {
        commands.contains { (try? send($0)) != nil }
    }

    func hasScriptingAddition() -> Bool {
        app_has_scripting_addition()
    }

    func spaces() throws -> [Space] {
        let text = try send(["query", "--spaces", "id,index,display,type,label,has-focus"])
        return try JSONDecoder().decode([Space].self, from: Data(text.utf8))
    }

    /// What macOS calls the display with this index.
    func displayID(_ index: Int) throws -> UInt32 {
        let text = try send(["query", "--displays", "id", "--display", String(index)])
        return try JSONDecoder().decode([String: UInt32].self, from: Data(text.utf8))["id"] ?? 0
    }
}
