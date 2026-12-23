import SwiftUI

/// What a yabai+ shows that is not allowed to control windows yet. It goes on by itself once it is.
@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private let model = WelcomeModel()
    private let window: NSWindow

    override init() {
        window = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView(model: model)))
        super.init()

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

    private func waitUntilReady() async {
        while !model.isReady {
            try? await Task.sleep(for: .seconds(1))
            model.update()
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
