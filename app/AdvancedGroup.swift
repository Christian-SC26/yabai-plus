import SwiftUI

struct AdvancedGroup: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section {
            Toggle(localized("Start at login", "Запускать при входе в систему"), isOn: $model.startsAtLogin)
            Toggle(localized("Show the icon in the menu bar", "Показывать значок в строке меню"), isOn: $model.showsIcon)
            LabeledContent {
                if let link = model.commandLink {
                    Text(verbatim: link.path)
                } else {
                    Button(localized("Install", "Установить")) {
                        Task { await model.installCommand() }
                    }
                }
            } label: {
                Text(verbatim: localized("Command for the terminal", "Команда для терминала"))
                Text(verbatim: localized("yabai-plus, also for key bindings and scripts.", "yabai-plus, в том числе для сочетаний клавиш и скриптов."))
            }
        } header: {
            Text(verbatim: "yabai+")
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
