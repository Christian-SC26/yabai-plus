import SwiftUI

struct BarControl: View {
    @Bindable var model: SettingsModel
    let key: String

    var body: some View {
        if model[barMode: key] != "off" {
            field(localized("top", "сверху"), value: $model[barTop: key])
            field(localized("bottom", "снизу"), value: $model[barBottom: key])
        }
        Picker(selection: $model[barMode: key]) {
            Text(verbatim: localized("Off", "Нет")).tag("off")
            Text(verbatim: localized("Main display", "На главном дисплее")).tag("main")
            Text(verbatim: localized("All displays", "На всех дисплеях")).tag("all")
        } label: {
            Text(verbatim: localized("Displays", "Дисплеи"))
        }
        .fixedSize()
    }

    private func field(_ title: String, value: Binding<Int>) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: title)
                .foregroundStyle(.secondary)
            TextField(title, value: value, format: .number)
                .multilineTextAlignment(.trailing)
                .frame(width: 40)
        }
    }
}
