import AppKit

/// A menu item that runs a closure.
@MainActor
final class MenuItem: NSMenuItem {
    private let run: (@MainActor () -> Void)?

    init(title: String, key: String, action: (@MainActor () -> Void)?) {
        run = action
        super.init(title: title, action: action == nil ? nil : #selector(runAction), keyEquivalent: key)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("not in a nib")
    }

    @objc private func runAction() {
        run?()
    }
}
