import AppKit

// NOTE: it is not shown, as yabai+ has no icon in the Dock, but the keys of the settings window come from it.
@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let menu = NSMenu()
        add(to: menu, [
            (localized("Undo", "Отменить"), Selector(("undo:")), "z"),
            (localized("Cut", "Вырезать"), #selector(NSText.cut), "x"),
            (localized("Copy", "Копировать"), #selector(NSText.copy(_:)), "c"),
            (localized("Paste", "Вставить"), #selector(NSText.paste), "v"),
            (localized("Select All", "Выбрать всё"), #selector(NSText.selectAll), "a"),
            (localized("Minimize", "Свернуть"), #selector(NSWindow.performMiniaturize), "m"),
            (localized("Close", "Закрыть"), #selector(NSWindow.performClose), "w"),
        ])
        return menu
    }

    /// The example is in the Dock and has a menu bar.
    static func makeForExample() -> NSMenu {
        let menu = NSMenu()
        add(to: menu, [
            (localized("Close", "Закрыть"), #selector(NSWindow.performClose), "w"),
            (localized("End the Example", "Завершить пример"), #selector(NSApplication.terminate), "q"),
        ])
        return menu
    }

    private static func add(to menu: NSMenu, _ items: [(title: String, action: Selector, key: String)]) {
        let submenu = NSMenu()
        for item in items {
            submenu.addItem(withTitle: item.title, action: item.action, keyEquivalent: item.key)
        }
        menu.addItem(NSMenuItem())
        menu.items.last?.submenu = submenu
    }
}
