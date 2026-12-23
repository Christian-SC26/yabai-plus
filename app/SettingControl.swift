import SwiftUI

struct SettingControl: View {
    @Bindable var model: SettingsModel
    let setting: Setting

    var body: some View {
        switch setting.control {
        case .toggle:
            Toggle(setting.title, isOn: $model[isOn: setting.key])
                .toggleStyle(.switch)
                // NOTE: a switch beside a label of its own can not be pressed with VoiceOver otherwise.
                .accessibilityAction { model[isOn: setting.key].toggle() }
        case .choice(let choices):
            Picker(setting.title, selection: $model[text: setting.key]) {
                ForEach(choices) { choice in
                    Text(verbatim: choice.title).tag(choice.value)
                }
            }
            .fixedSize()
        case .points(let range):
            NumberControl(title: setting.title, value: $model[wholeNumber: setting.key], range: range, unit: localized("pt", "пт"), format: .number.precision(.fractionLength(0)))
        case .fraction(let range):
            Slider(value: $model[number: setting.key], in: range) { Text(verbatim: setting.title) }
                .frame(width: NumberControl.sliderWidth)
            Text(model[number: setting.key], format: .percent.precision(.fractionLength(0)))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: NumberControl.valueWidth, alignment: .trailing)
        case .seconds:
            NumberControl(title: setting.title, value: $model[number: setting.key], range: 0...1, unit: localized("s", "с"), format: .number.precision(.fractionLength(0...2)))
        case .color:
            ColorPicker(setting.title, selection: $model[color: setting.key])
        case .bar:
            BarControl(model: model, key: setting.key)
        }
    }
}
