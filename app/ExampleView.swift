import SwiftUI

struct ExampleView: View {
    let number: Int
    let tile: ExampleTile
    let action: () -> Void

    var body: some View {
        // NOTE: a window can get any size here, down to the strip of an accordion.
        ViewThatFits {
            VStack(spacing: 16) {
                Text(verbatim: String(number))
                    .font(.system(size: 160, weight: .black, design: .rounded))
                    .accessibilityHidden(true)
                VStack(spacing: 28) {
                    details
                    command
                }
            }
            VStack(spacing: 16) {
                details
                command
            }
            details
            VStack(spacing: 10) {
                title
                button
            }
            title
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(tile.textColor)
        .padding(20)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .background(tile.color)
    }

    private var details: some View {
        VStack(spacing: 12) {
            title
            Text(verbatim: tile.text)
                .font(.title3)
                .frame(minWidth: 200, maxWidth: 380)
                .fixedSize(horizontal: false, vertical: true)
            button
                .padding(.top, 8)
        }
    }

    @ViewBuilder
    private var command: some View {
        if !tile.command.isEmpty {
            Text(verbatim: "yabai-plus -m window \(tile.command.joined(separator: " "))")
                .font(.callout.monospaced())
                .textSelection(.enabled)
        }
    }

    private var title: some View {
        Text(verbatim: tile.title)
            .font(.title)
            .bold()
    }

    private var button: some View {
        Button(action: action) {
            Text(verbatim: tile.button)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tile.color)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(tile.textColor, in: .capsule)
        }
        .buttonStyle(.plain)
    }
}
