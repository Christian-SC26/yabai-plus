import SwiftUI

@MainActor
final class ExampleWindow: NSWindow {
    let tile: ExampleTile

    init(number: Int, tile: ExampleTile, action: @escaping (ExampleWindow) -> Void) {
        self.tile = tile
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 420), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)

        title = "\(number) · \(tile.title)"
        titlebarAppearsTransparent = true
        appearance = NSAppearance(named: tile.textColor == .white ? .darkAqua : .aqua)
        isReleasedWhenClosed = false
        isRestorable = false
        tabbingMode = .disallowed
        animationBehavior = .none

        let view = NSHostingView(rootView: ExampleView(number: number, tile: tile) { [weak self] in
            if let self { action(self) }
        })
        // NOTE: or the window can not get narrower than its text.
        view.sizingOptions = []
        contentView = view
        contentMinSize = NSSize(width: 120, height: 40)
        center()
    }
}
