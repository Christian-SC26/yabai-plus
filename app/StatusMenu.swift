import AppKit

@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private static let animations = ["window_animation_duration": "0.2", "layout_animation_duration": "0.2", "space_animation_duration": "0.3"]
    private static let gaps = ["window_gap", "top_padding", "bottom_padding", "left_padding", "right_padding"]

    private let model: SettingsModel
    private let settingsWindow: SettingsWindow
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private var visibility: NSKeyValueObservation?

    init(model: SettingsModel, settingsWindow: SettingsWindow) {
        self.model = model
        self.settingsWindow = settingsWindow
        super.init()

        item.button?.image = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "yabai+")
        item.behavior = .removalAllowed
        item.autosaveName = "yabai-plus"
        model.showsIcon = item.isVisible
        model.showIcon = { [item] in item.isVisible = $0 }
        visibility = item.observe(\.isVisible) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.updateVisibility() }
        }
        menu.delegate = self
        item.menu = menu
        fill()
    }

    // NOTE: the menu opens with what is known, and shows what is true now a moment later. Waiting for the daemon here could
    // make it wait for this thread.
    func menuWillOpen(_ menu: NSMenu) {
        fill()
        Task {
            await model.load(Self.gaps + Self.animations.keys)
            fill()
        }
    }

    private func updateVisibility() {
        model.showsIcon = item.isVisible
    }

    private func fill() {
        menu.removeAllItems()

        if let space = model.spaces.first(where: \.hasFocus) {
            menu.addItem(.sectionHeader(title: space.name))
            for layout in Layout.allCases {
                let item = add(layout.title, layout.symbol) { [model] in model.set(space.layoutKey, layout.rawValue) }
                item.state = model[text: space.layoutKey] == layout.rawValue ? .on : .off
            }
            menu.addItem(.separator())
        }

        let gaps = add(localized("Gaps", "Отступы"), "square.dashed")
        gaps.submenu = NSMenu()
        for (title, size) in [(localized("None", "Нет"), 0), (localized("Small", "Маленькие"), 8), (localized("Medium", "Средние"), 16), (localized("Large", "Большие"), 24)] {
            let item = add(title, to: gaps.submenu) { [model] in Self.gaps.forEach { model.set($0, String(size)) } }
            item.state = Self.gaps.allSatisfy { model[number: $0] == Double(size) } ? .on : .off
        }

        let isAnimated = Self.animations.keys.contains { model[number: $0] > 0 }
        add(localized("Animations", "Анимации"), "wind") { [weak self] in self?.setAnimated(!isAnimated) }.state = isAnimated ? .on : .off
        menu.addItem(.separator())

        add(localized("Settings…", "Настройки…"), "gearshape", key: ",") { [settingsWindow] in settingsWindow.show() }
        add(localized("Open yabairc", "Открыть yabairc"), "doc.text", action: AppActions.openConfig)
        if let example = AppActions.example {
            add(localized("End the Example", "Завершить пример"), "xmark.rectangle") { example.terminate() }
        } else {
            add(localized("Show an Example", "Показать пример"), "play.rectangle", action: AppActions.showExample)
        }
        menu.addItem(.separator())
        add(localized("Restart yabai+", "Перезапустить yabai+"), "arrow.clockwise") { [model] in
            model.saveNow()
            AppActions.restart()
        }
        add(localized("Quit yabai+", "Завершить yabai+"), "power") { [model] in
            model.saveNow()
            AppActions.quit()
        }
    }

    /// Turns all animations off, or back to how they were.
    private func setAnimated(_ isAnimated: Bool) {
        guard isAnimated else {
            Self.animations.keys.forEach { model.set($0, "0") }
            return
        }

        Self.animations.keys.forEach(model.reset)
        guard Self.animations.keys.allSatisfy({ model[number: $0] == 0 }) else { return }
        Self.animations.forEach { model.set($0.key, $0.value) }
    }

    @discardableResult
    private func add(_ title: String, _ symbol: String? = nil, key: String = "", to submenu: NSMenu? = nil, action: (@MainActor () -> Void)? = nil) -> NSMenuItem {
        let item = MenuItem(title: title, key: key, action: action)
        item.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        (submenu ?? menu).addItem(item)
        return item
    }
}
