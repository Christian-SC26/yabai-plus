import SwiftUI

/// Shown beside a setting that the app changed, to go back to what `yabairc` says.
struct ResetButton: View {
    let model: SettingsModel
    let key: String

    var body: some View {
        if let original = model.original(of: key) {
            Button(localized("Undo the change", "Вернуть как было"), systemImage: "arrow.uturn.backward") {
                model.reset(key)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help(localized("Changed here. Go back to \(original)", "Изменено здесь. Вернуть \(original)"))
        }
    }
}
