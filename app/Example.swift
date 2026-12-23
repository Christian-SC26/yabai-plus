import AppKit

/// A row of the `scroll` layout to try things with: every kind of column, on a space of its own.
///
/// It is a yabai+ of its own (`yabai+ --example`), because yabai+ leaves its own windows alone. It asks the window manager over
/// the socket for everything, like a key binding does.
@MainActor
final class Example: NSObject, NSApplicationDelegate {
    private static let arrows: [NSEvent.SpecialKey: [[String]]] = [
        .leftArrow: [["--focus", "west"]],
        .rightArrow: [["--focus", "east"]],
        .upArrow: [["--focus", "north"], ["--focus", "stack.prev"]],
        .downArrow: [["--focus", "south"], ["--focus", "stack.next"]],
    ]

    private let space = ExampleSpace()
    private var windows: [ExampleWindow] = []
    private var keys: Any?
    private var isEnding = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]), let key = event.specialKey, let commands = Self.arrows[key] else { return event }
            Task { await Daemon.shared.sendFirst(of: commands.map { ["window"] + $0 }) }
            return nil
        }
        Task { await fill() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !isEnding {
            isEnding = true
            Task {
                await space.leave()
                windows.forEach { $0.orderOut(nil) }
                await space.remove()
                sender.reply(toApplicationShouldTerminate: true)
            }

            // NOTE: whatever happens to the window manager in the meantime, an example without windows may not stay.
            DispatchQueue.global().asyncAfter(deadline: .now() + 6) { exit(EXIT_SUCCESS) }
        }
        return .terminateLater
    }

    private func fill() async {
        do {
            try await space.open()
        } catch {
            let alert = NSAlert()
            alert.messageText = localized("The example could not be opened", "Не удалось открыть пример")
            alert.informativeText = (error as? Daemon.Failure)?.message ?? error.localizedDescription
            alert.runModal()
            return NSApp.terminate(nil)
        }

        for (index, tile) in ExampleTile.all.enumerated() {
            guard !isEnding else { return }
            let window = ExampleWindow(number: index + 1, tile: tile, action: run)
            window.makeKeyAndOrderFront(nil)
            if index == 0 { app_focus_window(UInt32(window.windowNumber)) }
            await place(window)
            windows.append(window)
        }

        if let first = windows.first { await send(first, ["--focus"]) }
    }

    private func place(_ window: ExampleWindow) async {
        await waitUntilTiled(window)
        switch window.tile.place {
        case .column:
            break
        case .below:
            await send(window, ["--toggle", "column"])
        case .stacked:
            if let below = windows.last { await send(below, ["--stack", String(window.windowNumber)]) }
        }
        if !window.tile.setup.isEmpty { await send(window, window.tile.setup) }
    }

    private func run(_ window: ExampleWindow) {
        guard !window.tile.command.isEmpty else { return NSApp.terminate(nil) }
        Task { await send(window, window.tile.command) }
    }

    private func waitUntilTiled(_ window: ExampleWindow) async {
        for _ in 0..<60 {
            // NOTE: a window that is not known yet has no role.
            let text = try? await Daemon.shared.send(["query", "--windows", "role", "--window", String(window.windowNumber)])
            if let text, text.contains(NSAccessibility.Role.window.rawValue) { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    @discardableResult
    private func send(_ window: ExampleWindow, _ command: [String]) async -> Bool {
        (try? await Daemon.shared.send(["window", String(window.windowNumber)] + command)) != nil
    }
}
