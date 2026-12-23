import SwiftUI

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let model: SettingsModel
    private var window: NSWindow?

    init(model: SettingsModel) {
        self.model = model
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        app_focus_window(UInt32(window.windowNumber))
        // NOTE: or the first field has focus, and a key that was meant for another window changes a setting.
        window.makeFirstResponder(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        Task { await model.load() }
    }

    func windowDidResignKey(_ notification: Notification) {
        model.keys.stopRecording()
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
        window.title = localized("yabai+ Settings", "Настройки yabai+")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .moveToActiveSpace
        window.setContentSize(NSSize(width: 860, height: 620))
        window.center()
        window.setFrameAutosaveName("settings")
        window.delegate = self
        return window
    }
}
