import SwiftUI

struct WelcomeView: View {
    let model: WelcomeModel
    let askForAccess: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(nsImage: Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage)
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(verbatim: localized("Welcome to yabai+", "Добро пожаловать в yabai+"))
                    .font(.largeTitle)
                    .bold()
                Text(verbatim: localized("It arranges your windows, so macOS has to allow it to control them.", "Он расставляет окна, поэтому macOS должна разрешить ему управлять ими."))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 16) {
                RequirementRow(title: localized("Control of windows", "Управление окнами"), help: accessHelp, isMet: model.hasAccess, button: localized("Allow…", "Разрешить…"), action: askForAccess)
                if !model.hasSeparateSpaces {
                    RequirementRow(title: localized("Separate spaces", "Отдельные пространства"), help: spacesHelp, isMet: false, button: localized("Open…", "Открыть…"), action: openDesktopSettings)
                }
            }
            .padding()
            .background(.quinary, in: .rect(cornerRadius: 12))
            Text(verbatim: localized("yabai+ goes on by itself as soon as this is done.", "Как только всё будет готово, yabai+ продолжит сам."))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(32)
        .frame(width: 520)
    }

    private var accessHelp: String {
        if #available(macOS 27.3, *) {
            localized("In System Settings, click + below the list and choose yabai+. Then click “Override System Protections”, not “Choose Apps”, and confirm each item. The entry then reads “Control your entire Mac and all apps”.",
                      "В «Системных настройках» нажмите «+» под списком и выберите yabai+. Затем нажмите «Обойти защиту системы», а не «Выбор приложений», и подтвердите каждый пункт. После этого в строке будет написано «Управление Mac и всеми приложениями».")
        } else {
            localized("Turn on yabai+ in System Settings → Privacy & Security → Accessibility.", "Включите yabai+ в «Системные настройки» → «Конфиденциальность и безопасность» → «Универсальный доступ».")
        }
    }

    private var spacesHelp: String {
        localized("Turn on “Displays have separate Spaces” in System Settings → Desktop & Dock, then log out and in again.", "Включите отдельные пространства для дисплеев в «Системные настройки» → «Рабочий стол и Dock», затем выйдите из системы и войдите снова.")
    }

    private func openDesktopSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}
