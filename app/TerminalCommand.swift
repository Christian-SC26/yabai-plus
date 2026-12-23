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
        if let type = try? files.attributesOfItem(atPath: link.path)[.type] as? FileAttributeType {
            guard type == .typeSymbolicLink else {
                throw Failure(message: localized("\(link.path) is another program. Remove it first.", "\(link.path) — другая программа. Сначала удалите её."))
            }
            try files.removeItem(at: link)
        }
        try files.createSymbolicLink(at: link, withDestinationURL: command)
    }

    /// Without Homebrew the folder belongs to the system, and often is not there yet.
    private static func installAsAdministrator() throws {
        let shell = "mkdir -p /usr/local/bin && ln -sfn '\(command.path)' /usr/local/bin/\(name)"
        let process = try Process.run(URL(filePath: "/usr/bin/osascript"), arguments: ["-e", "do shell script \"\(shell)\" with administrator privileges"])
        process.waitUntilExit()
    }
}
