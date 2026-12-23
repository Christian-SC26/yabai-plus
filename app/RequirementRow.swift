import SwiftUI

struct RequirementRow: View {
    let title: String
    let help: String
    let isMet: Bool
    let button: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isMet ? "checkmark.circle.fill" : "circle.dashed")
                .font(.title2)
                .foregroundStyle(isMet ? .green : .secondary)
                .accessibilityLabel(isMet ? localized("Done", "Готово") : localized("Missing", "Не хватает"))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(.headline)
                Text(verbatim: help)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(button, action: action)
                .buttonStyle(.borderedProminent)
                .disabled(isMet)
        }
    }
}
