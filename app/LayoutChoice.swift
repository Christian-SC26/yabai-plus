import AppKit
import Observation

// NOTE: what the window for the first start shows. @State is a macro that comes with Xcode only.
@MainActor
@Observable
final class LayoutChoice {
    static let layouts = [Layout.bsp, .scroll, .accordion, .float]

    var selected = Layout.bsp

    // NOTE: VoiceOver has the same modifiers for its own commands.
    var usesKeys = !NSWorkspace.shared.isVoiceOverEnabled
}
