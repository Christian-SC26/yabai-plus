import SwiftUI

/// Asks for a layout at the first start, as yabai+ leaves all windows alone without one.
@MainActor
final class LayoutChoiceWindow: NSObject, NSWindowDelegate {
    private static let wasAsked = "wasAskedForLayout"

    private let model: SettingsModel
    private let choice = LayoutChoice()
    private let window: NSWindow

    /// Only somebody without a configuration is asked, and only once.
    static func isNeeded(for model: SettingsModel) -> Bool {
        String(cString: app_config_file()).isEmpty && !model.hasChanges && !UserDefaults.standard.bool(forKey: wasAsked)
    }

    init(model: SettingsModel) {
        self.model = model
        window = NSWindow()
        super.init()

        window.contentViewController = NSHostingController(rootView: LayoutChoiceView(choice: choice, showExample: AppActions.showExample) { [weak self] in self?.use() })
        window.title = "yabai+"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
        app_focus_window(UInt32(window.windowNumber))
    }

    func windowWillClose(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: Self.wasAsked)
    }

    private func use() {
        model.set("layout", choice.selected.rawValue)
        if choice.usesKeys { model.keys.isEnabled = true }
        window.close()
    }
}
