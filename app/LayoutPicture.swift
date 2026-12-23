import SwiftUI

/// A small display with windows in a layout.
struct LayoutPicture: View {
    let layout: Layout

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 260
            for window in windows {
                let frame = CGRect(x: window.frame.minX * scale, y: window.frame.minY * scale, width: window.frame.width * scale, height: window.frame.height * scale)
                let shape = Path(roundedRect: frame, cornerRadius: 7 * scale)
                // NOTE: windows on top of others hide them, also with a color that lets the background through.
                context.fill(shape, with: .style(.background))
                context.fill(shape, with: window.hasFocus ? .style(.tint) : .style(.secondary.opacity(window.opacity)))
            }
        }
        .aspectRatio(260 / 164, contentMode: .fit)
        .background(.quaternary)
        .clipShape(.rect(cornerRadius: 9))
        .accessibilityHidden(true)
    }

    private struct Window {
        let frame: CGRect
        var hasFocus = false
        var opacity = 0.7

        init(_ x: Double, _ y: Double, _ width: Double, _ height: Double, hasFocus: Bool = false, opacity: Double = 0.7) {
            frame = CGRect(x: x, y: y, width: width, height: height)
            self.hasFocus = hasFocus
            self.opacity = opacity
        }
    }

    private var windows: [Window] {
        switch layout {
        case .bsp:       [Window(12, 12, 146, 140, hasFocus: true), Window(166, 12, 82, 66), Window(166, 86, 82, 66)]
        case .stack:     [Window(20, 12, 220, 140), Window(12, 20, 236, 132, hasFocus: true)]
        case .scroll:    [Window(-60, 12, 96, 140), Window(44, 12, 172, 140, hasFocus: true), Window(224, 12, 96, 140)]
        case .accordion: [Window(12, 12, 236, 60), Window(12, 92, 236, 60), Window(12, 30, 236, 104, hasFocus: true)]
        case .float:     [Window(24, 20, 120, 76), Window(126, 48, 110, 88, opacity: 0.45), Window(66, 66, 112, 76, hasFocus: true)]
        }
    }
}
