import Foundation

/// The link to `yabai-plus` in the application, which makes it a command in the terminal and in key bindings.
enum TerminalCommand {
    struct Failure: Error {
        let message: String
    }

    private static let name = "yabai-plus"
    private static let folders = [URL(filePath: "/opt/homebrew/bin"), URL(filePath: "/usr/local/bin")]

    private static var command: URL {
        Bundle.main.bundleURL.appending(path: "Contents/MacOS/\(name)")
    }

    /// Where the link is, or nil if there is none that leads to this application.
    static var link: URL? {
        folders.map { $0.appending(path: name) }.first { $0.resolvingSymlinksInPath() == command.resolvingSymlinksInPath() }
    }

    @concurrent
    static func install() async throws {
        let files = FileManager.default
        guard let folder = folders.first(where: { files.isWritableFile(atPath: $0.path) }) else { return try installAsAdministrator() }

        let link = folder.appending(path: name)
        if try hasLink(at: link) { try files.removeItem(at: link) }
        try files.createSymbolicLink(at: link, withDestinationURL: command)
    }

    /// Whether there is a link already. Anything else in its place is not ours to replace.
    private static func hasLink(at link: URL) throws -> Bool {
        guard let type = try? FileManager.default.attributesOfItem(atPath: link.path)[.type] as? FileAttributeType else { return false }
        guard type == .typeSymbolicLink else {
            throw Failure(message: localized("\(link.path) is another program. Remove it first.", "\(link.path) — другая программа. Сначала удалите её."))
        }
        return true
    }

    /// Without Homebrew the folder belongs to the system, and often is not there yet.
    private static func installAsAdministrator() throws {
        let link = URL(filePath: "/usr/local/bin").appending(path: name)
        _ = try hasLink(at: link)

        // NOTE: the application can be in a folder with any name, so its path is an argument that AppleScript quotes.
        let script = """
            on run {linkedPath, linkPath}
                do shell script "mkdir -p /usr/local/bin && ln -sfn " & quoted form of linkedPath & " " & quoted form of linkPath with administrator privileges
            end run
            """
        let process = Process()
        let errors = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script, command.path, link.path]
        process.standardError = errors
        try process.run()
        let text = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()

        // NOTE: -128 means that whoever was asked for the password canceled it.
        guard process.terminationStatus == 0 || text.contains("(-128)") else {
            throw Failure(message: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
