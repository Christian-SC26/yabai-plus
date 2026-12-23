import AppKit

@MainActor
private final class App {
    static var shared: App?
    static let delegate = AppDelegate()
    static var wasWelcomed = false

    private let model: SettingsModel
    let settingsWindow: SettingsWindow
    private let statusMenu: StatusMenu
    private var layoutChoiceWindow: LayoutChoiceWindow?
    private var configExit: (any DispatchSourceProcess)?
    private var isStarted = false

    init() {
        model = SettingsModel(configFile: AppActions.configFile)
        settingsWindow = SettingsWindow(model: model)
        statusMenu = StatusMenu(model: model, settingsWindow: settingsWindow)
    }

    func begin(configPID: pid_t) {
        guard configPID > 0 else { return applySavedSettings() }

        // NOTE: what was changed in the app wins over yabairc, so it has to come after it. A yabairc that does not end, for
        // example because it waits for a program of its own, is not waited for.
        let source = DispatchSource.makeProcessSource(identifier: configPID, eventMask: .exit, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.applySavedSettings() }
        }
        source.activate()
        configExit = source

        Task {
            try? await Task.sleep(for: .seconds(10))
            applySavedSettings()
        }
    }

    private func startKeys() {
        model.keys.start { [model, settingsWindow] effect in
            switch effect {
            case .commands:   break
            case .nextLayout: Task { await model.selectNextLayout() }
            case .settings:   settingsWindow.show()
            }
        }
    }

    private func showFirstWindow() {
        if LayoutChoiceWindow.isNeeded(for: model) {
            let window = LayoutChoiceWindow(model: model)
            layoutChoiceWindow = window
            window.show()
        } else if Self.wasWelcomed {
            settingsWindow.show()
        }
    }

    static func prepare() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        application.mainMenu = MainMenu.make()
        application.delegate = delegate
    }

    static func showAlert(_ title: String, _ text: String) {
        prepare()
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }

    private func applySavedSettings() {
        guard !isStarted else { return }
        isStarted = true
        configExit = nil
        Task {
            await model.applySavedSettings()
            app_config_loaded()
            startKeys()
            await model.load()
            showFirstWindow()
        }
    }
}

@c(app_welcome)
public func appWelcome() {
    MainActor.assumeIsolated {
        App.prepare()

        let window = WelcomeWindow()
        App.delegate.reopen = window.show

        // NOTE: a window can not get focus before the run loop runs.
        Task { window.show() }
        NSApp.run()
        App.wasWelcomed = true
    }
}

@c(app_begin)
public func appBegin(_ configPID: Int32) {
    MainActor.assumeIsolated {
        App.prepare()

        let app = App()
        App.shared = app
        App.delegate.reopen = app.settingsWindow.show
        app.begin(configPID: configPID)
    }
}

@c(app_example)
public func appExample() {
    MainActor.assumeIsolated {
        let example = Example()
        NSApplication.shared.setActivationPolicy(.regular)
        NSApp.mainMenu = MainMenu.makeForExample()
        NSApp.delegate = example
        withExtendedLifetime(example) { NSApp.run() }
    }
}

@c(app_show_settings)
public func appShowSettings() {
    MainActor.assumeIsolated {
        App.shared?.settingsWindow.show()
    }
}

@c(app_show_wrong_folder)
public func appShowWrongFolder() {
    MainActor.assumeIsolated {
        App.showAlert(localized("Move yabai+ to the Applications folder", "Переместите yabai+ в папку «Программы»"),
                      localized("Then open it from there.", "И откройте его оттуда."))
    }
}

@c(app_show_start_failure)
public func appShowStartFailure() {
    MainActor.assumeIsolated {
        App.showAlert(localized("yabai+ could not be started", "yabai+ не запустился"),
                      localized("Check that it is turned on in System Settings → General → Login Items & Extensions.", "Проверьте, что он включён в «Системные настройки» → «Основные» → «Объекты входа и расширения»."))
    }
}
