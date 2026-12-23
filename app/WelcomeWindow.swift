import SwiftUI

/// What a yabai+ shows that is not allowed to control windows yet. It goes on by itself once it is.
@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private let model = WelcomeModel()
    private let window: NSWindow
    private var isWaitingForSettings = false

    override init() {
        window = NSWindow()
        super.init()

        window.contentViewController = NSHostingController(rootView: WelcomeView(model: model, askForAccess: askForAccess))
        window.title = "yabai+"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()

        // NOTE: above System Settings, so that it can be read there. It also shows up at all this way, as macOS does not give
        // focus to a program that launchd started.
        window.level = .floating

        Task { await waitUntilReady() }
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    // NOTE: launchd does not start it again after this. It does at the next login, or when yabai+ is opened.
    func windowWillClose(_ notification: Notification) {
        exit(EXIT_SUCCESS)
    }

    private func askForAccess() {
        // NOTE: since 27.3 a program that has looked for its access is in the menu of the add button there. Before, it has to ask
        // to get into the list.
        if #unavailable(macOS 27.3) { app_ask_for_access() }

        guard let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
        isWaitingForSettings = true
    }

    /// Once only, as soon as System Settings has a window: what to do has to be readable without covering where to do it.
    private func moveBesideSettings() {
        guard let settings = Self.settingsFrame(), let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: settings.midX, y: settings.midY)) }) else { return }
        isWaitingForSettings = false

        let gap = 16.0
        let area = screen.visibleFrame
        var frame = window.frame

        if settings.minX - area.minX > area.maxX - settings.maxX {
            frame.origin.x = max(area.minX, settings.minX - gap - frame.width)
        } else {
            frame.origin.x = min(area.maxX - frame.width, settings.maxX + gap)
        }

        frame.origin.y = max(area.minY, min(settings.maxY, area.maxY) - frame.height)
        window.setFrame(frame, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private static func settingsFrame() -> CGRect? {
        guard let settings = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]],
              let window = windows.first(where: { $0[kCGWindowOwnerPID] as? pid_t == settings.processIdentifier && $0[kCGWindowLayer] as? Int == 0 }),
              let bounds = window[kCGWindowBounds] as? [String: Any],
              var frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
              let primary = NSScreen.screens.first else { return nil }

        // NOTE: the window server counts from the top of the primary display, AppKit from its bottom.
        frame.origin.y = primary.frame.maxY - frame.maxY
        return frame
    }

    private func waitUntilReady() async {
        while !model.isReady {
            try? await Task.sleep(for: .seconds(1))
            model.update()
            if isWaitingForSettings { moveBesideSettings() }
        }

        window.delegate = nil
        window.close()

        // NOTE: the run loop looks whether it was stopped after an event only.
        NSApp.stop(nil)
        if let event = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0) {
            NSApp.postEvent(event, atStart: true)
        }
    }
}
