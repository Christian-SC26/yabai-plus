import SwiftUI

struct KeyGroups: View {
    @Bindable var keys: KeyBindings

    var body: some View {
        Section {
            Toggle(isOn: $keys.isEnabled) {
                Text(verbatim: localized("Key bindings of yabai+", "Сочетания клавиш yabai+"))
                Text(verbatim: localized("Leave them off if another program such as skhd does this.", "Не включайте, если за клавиши отвечает другая программа, например skhd."))
            }
        }
        ForEach(KeyAction.groups, id: \.title) { group in
            Section {
                ForEach(group.actions) { action in
                    KeyRow(keys: keys, action: action)
                }
            } header: {
                Text(verbatim: group.title)
            }
        }
        Section {
            Button(localized("Go back to the original keys", "Вернуть исходные сочетания"), action: keys.resetAll)
                .disabled(!keys.hasChanges)
        }
    }
}
