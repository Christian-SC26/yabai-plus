import SwiftUI

struct SettingsForm: View {
    let model: SettingsModel
    let section: SettingsSection

    var body: some View {
        Form {
            if section == .spaces { SpacesGroup(model: model) }
            SettingGroups(model: model, groups: section.groups)
            if section == .keys { KeyGroups(keys: model.keys) }
            if section == .advanced { AdvancedGroup(model: model) }
        }
        .formStyle(.grouped)
    }
}
