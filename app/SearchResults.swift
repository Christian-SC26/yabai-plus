import SwiftUI

struct SearchResults: View {
    let model: SettingsModel
    let search: String

    var body: some View {
        if groups.isEmpty, actions.isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            Form {
                SettingGroups(model: model, groups: groups)
                if !actions.isEmpty {
                    Section {
                        ForEach(actions) { action in
                            KeyRow(keys: model.keys, action: action)
                        }
                    } header: {
                        Text(verbatim: SettingsSection.keys.title)
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    private var actions: [KeyAction] {
        KeyAction.all.filter { $0.matches(search) }
    }

    private var groups: [SettingGroup] {
        SettingsSection.allCases.compactMap { section in
            let settings = section.groups.flatMap(\.settings).filter { $0.matches(search) }
            return settings.isEmpty ? nil : SettingGroup(title: section.title, settings: settings)
        }
    }
}
