import AppKit

@MainActor
private final class App {
    static var shared: App?

    private let model: SettingsModel
    let settingsWindow: SettingsWindow
    private let statusMenu: StatusMenu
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

    private func applySavedSettings() {
        guard !isStarted else { return }
        isStarted = true
        configExit = nil
        Task { await model.applySavedSettings() }
    }
}

@c(app_begin)
public func appBegin(_ configPID: Int32) {
    MainActor.assumeIsolated {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = MainMenu.make()

        let app = App()
        App.shared = app
        app.begin(configPID: configPID)
    }
}

@c(app_show_settings)
public func appShowSettings() {
    MainActor.assumeIsolated {
        App.shared?.settingsWindow.show()
    }
}
