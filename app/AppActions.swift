import AppKit

@MainActor
enum AppActions {
    static var configFile: URL {
        let path = String(cString: app_config_file())
        if !path.isEmpty { return URL(filePath: path) }

        // NOTE: there is none yet. It is looked for in the same places at the start (get_config_file).
        let environment = ProcessInfo.processInfo.environment
        let folder = environment["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : URL(filePath: $0) }
        return (folder ?? .homeDirectory.appending(path: ".config")).appending(path: "yabai-plus/yabairc")
    }

    static func openConfig() {
        let file = configFile
        if !FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? "#!/usr/bin/env sh\n".write(to: file, atomically: true, encoding: .utf8)
        }

        // NOTE: a script that can be executed would be run and not shown, so an editor is asked for by name.
        let editor = NSWorkspace.shared.urlForApplication(toOpen: .plainText) ?? URL(filePath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([file], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
    }

    /// The example, if it is open. It is the same program, started a second time.
    static var example: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").first {
            $0.processIdentifier != getpid() && $0.activationPolicy == .regular
        }
    }

    static func showExample() {
        if let example {
            example.activate()
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.addsToRecentItems = false
        configuration.arguments = ["--example"]
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
    }

    static func restart() {
        guard let executable = Bundle.main.executableURL else { return }
        _ = try? Process.run(executable, arguments: ["--restart-service"])
    }

    // NOTE: launchd starts it again after any other end.
    static func quit() {
        exit(EXIT_SUCCESS)
    }
}
