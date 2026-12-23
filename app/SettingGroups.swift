import SwiftUI

struct SettingGroups: View {
    let model: SettingsModel
    let groups: [SettingGroup]

    var body: some View {
        ForEach(groups) { group in
            Section {
                ForEach(group.settings) { setting in
                    SettingRow(model: model, setting: setting)
                }
            } header: {
                Text(verbatim: group.title)
            }
        }
    }
}
