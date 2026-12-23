import SwiftUI

struct SearchResults: View {
    let model: SettingsModel
    let search: String

    var body: some View {
        if groups.isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            Form {
                SettingGroups(model: model, groups: groups)
            }
            .formStyle(.grouped)
        }
    }

    private var groups: [SettingGroup] {
        SettingsSection.allCases.compactMap { section in
            let settings = section.groups.flatMap(\.settings).filter { $0.matches(search) }
            return settings.isEmpty ? nil : SettingGroup(title: section.title, settings: settings)
        }
    }
}
