import SwiftUI

/// A slider for a rough value, with a field beside it for an exact one, which can also be outside of the range.
struct NumberControl: View {
    static let sliderWidth = 170.0
    static let valueWidth = 64.0

    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String
    let format: FloatingPointFormatStyle<Double>

    var body: some View {
        Slider(value: $value, in: range) { Text(verbatim: title) }
            .frame(width: Self.sliderWidth)
        HStack(spacing: 4) {
            TextField(title, value: $value, format: format)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
            Text(verbatim: unit)
                .foregroundStyle(.secondary)
        }
        .frame(width: Self.valueWidth)
    }
}
