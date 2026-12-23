import SwiftUI

struct SettingRow: View {
    let model: SettingsModel
    let setting: Setting

    var body: some View {
        LabeledContent {
            HStack {
                ResetButton(model: model, key: setting.key)
                SettingControl(model: model, setting: setting)
                    .labelsHidden()
            }
        } label: {
            Text(verbatim: setting.title)
                .help("yabai-plus -m config \(setting.key)")
            if !setting.help.isEmpty {
                Text(verbatim: setting.help)
            }
            if setting.needsScriptingAddition, !model.hasScriptingAddition {
                Text(verbatim: localized("Needs the scripting addition", "Нужно дополнение для Dock"))
                    .foregroundStyle(.orange)
            }
        }
    }
}
