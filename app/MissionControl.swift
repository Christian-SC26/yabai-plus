import AppKit
import ApplicationServices

/// Adds and removes spaces with the buttons of Mission Control, as anything else needs System Integrity Protection to be
/// partially off.
@MainActor
enum MissionControl {
    static func addSpace(on display: CGDirectDisplayID) async throws {
        try await whileOpen(on: display) { spaces in
            let count = list(in: spaces).count
            guard let button = child(of: spaces, "mc.spaces.add") else { return }
            AXUIElementPerformAction(button, kAXPressAction as CFString)
            await wait { list(in: spaces).count > count }
        }
    }

    /// `count` is how many spaces the display has. Nothing is removed if Mission Control shows another number of them.
    static func removeSpace(at position: Int, of count: Int, on display: CGDirectDisplayID) async throws {
        try await whileOpen(on: display) { spaces in
            let buttons = list(in: spaces)
            guard buttons.count == count, buttons.indices.contains(position) else { return }
            AXUIElementPerformAction(buttons[position], "AXRemoveDesktop" as CFString)
            await wait { list(in: spaces).count < count }
        }
    }

    private static func whileOpen(on display: CGDirectDisplayID, _ run: @MainActor (AXUIElement) async -> Void) async throws {
        try await Daemon.shared.send(["space", "--toggle", "mission-control"])
        await wait { spaces(on: display) != nil }
        if let spaces = spaces(on: display) { await run(spaces) }
        try await Daemon.shared.send(["space", "--toggle", "mission-control"])
        await wait { spaces(on: display) == nil }
    }

    // NOTE: since macOS 27 it belongs to this program, and not to the Dock.
    private static func spaces(on display: CGDirectDisplayID) -> AXUIElement? {
        guard let manager = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.WindowManager").first else { return nil }
        let displays = children(of: AXUIElementCreateApplication(manager.processIdentifier)).filter { value(of: $0, kAXIdentifierAttribute) == "mc.display" }
        let match = displays.first { value(of: $0, "AXDisplayID") == display }
        return match.flatMap { child(of: $0, "mc.spaces") }
    }

    private static func list(in spaces: AXUIElement) -> [AXUIElement] {
        child(of: spaces, "mc.spaces.list").map(children) ?? []
    }

    private static func child(of element: AXUIElement, _ identifier: String) -> AXUIElement? {
        children(of: element).first { value(of: $0, kAXIdentifierAttribute) == identifier }
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        value(of: element, kAXChildrenAttribute) ?? []
    }

    private static func value<Value>(of element: AXUIElement, _ attribute: String) -> Value? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return value as? Value
    }

    private static func wait(until condition: () -> Bool) async {
        for _ in 0..<60 where !condition() {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
