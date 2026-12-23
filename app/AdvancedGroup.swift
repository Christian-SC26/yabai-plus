import SwiftUI

struct AdvancedGroup: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section {
            Toggle(localized("Show the icon", "Показывать значок"), isOn: $model.showsIcon)
        } header: {
            Text(verbatim: localized("Menu bar", "Строка меню"))
        }
        Section {
            LabeledContent {
                Button(localized("Open", "Открыть"), action: AppActions.openConfig)
            } label: {
                Text(verbatim: "yabairc")
                Text(verbatim: localized("Rules for applications, signals, and settings written by hand.", "Правила для программ, сигналы и настройки, написанные вручную."))
            }
            LabeledContent {
                Button(localized("Undo all…", "Вернуть всё…")) { model.asksToReset = true }
                    .disabled(!model.hasChanges)
            } label: {
                Text(verbatim: localized("Changes made here", "Изменения отсюда"))
                Text(verbatim: localized("Kept in \(path), and applied after yabairc.", "Хранятся в \(path) и применяются после yabairc."))
            }
            .confirmationDialog(localized("Go back to the settings of yabairc?", "Вернуться к настройкам из yabairc?"), isPresented: $model.asksToReset) {
                Button(localized("Undo all changes", "Вернуть всё как было"), role: .destructive, action: model.resetAll)
            }
        } header: {
            Text(verbatim: localized("Files", "Файлы"))
        }
    }

    private var path: String {
        (model.fileURL.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
    }
}
