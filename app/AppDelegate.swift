import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var reopen: (() -> Void)?

    // NOTE: yabai+ was opened again, for example in Finder. It has no icon in the Dock that could be clicked.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        reopen?()
        return false
    }
}
