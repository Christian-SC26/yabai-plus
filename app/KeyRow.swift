import SwiftUI

struct KeyRow: View {
    let keys: KeyBindings
    let action: KeyAction

    var body: some View {
        LabeledContent {
            HStack {
                if keys.isChanged(action) {
                    Button(localized("Undo the change", "Вернуть как было"), systemImage: "arrow.uturn.backward") { keys.reset(action) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help(localized("Changed here. Go back to \(title(of: action.combination))", "Изменено здесь. Вернуть \(title(of: action.combination))"))
                }
                Button(action: record) {
                    Text(verbatim: isRecorded ? localized("Press the keys", "Нажмите клавиши") : title(of: keys.combination(of: action)))
                        .foregroundStyle(isRecorded ? .secondary : .primary)
                        .frame(minWidth: 110)
                }
                .help(localized("Click to change. ⌫ removes the keys, ⎋ leaves them as they are.", "Щёлкните, чтобы изменить. ⌫ убирает сочетание, ⎋ оставляет как есть."))
            }
        } label: {
            Text(verbatim: action.title)
            if !action.help.isEmpty {
                Text(verbatim: action.help)
            }
            if keys.conflicts.contains(action.id) {
                Text(verbatim: localized("macOS uses these keys, see System Settings → Keyboard", "Занято в macOS, смотрите «Системные настройки» → «Клавиатура»"))
                    .foregroundStyle(.orange)
            }
        }
        .disabled(!keys.isEnabled)
    }

    private var isRecorded: Bool {
        keys.recorded == action.id
    }

    private func record() {
        isRecorded ? keys.stopRecording() : keys.record(action)
    }

    private func title(of combination: KeyCombination?) -> String {
        guard let combination else { return localized("None", "Нет") }
        return action.isNumbered ? "\(combination.title) … 9" : combination.title
    }
}
