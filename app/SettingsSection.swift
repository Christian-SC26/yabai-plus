enum SettingsSection: String, CaseIterable, Identifiable {
    case tiling, row, spaces, windows, look, motion, mouse, keys, fullscreen, advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tiling:     localized("Tiling", "Плитка")
        case .row:        localized("Scroll and Accordion", "Лента и аккордеон")
        case .spaces:     localized("Spaces and Displays", "Пространства и дисплеи")
        case .windows:    localized("Windows", "Окна")
        case .look:       localized("Appearance", "Внешний вид")
        case .motion:     localized("Animations", "Анимации")
        case .mouse:      localized("Focus and Mouse", "Фокус и мышь")
        case .keys:       localized("Keyboard", "Клавиатура")
        case .fullscreen: localized("Real Fullscreen", "Полный экран")
        case .advanced:   localized("Advanced", "Дополнительно")
        }
    }

    var symbol: String {
        switch self {
        case .tiling:     "rectangle.split.2x2"
        case .row:        "rectangle.split.3x1"
        case .spaces:     "display.2"
        case .windows:    "macwindow.on.rectangle"
        case .look:       "paintbrush"
        case .motion:     "wind"
        case .mouse:      "computermouse"
        case .keys:       "keyboard"
        case .fullscreen: "arrow.up.left.and.arrow.down.right"
        case .advanced:   "gearshape.2"
        }
    }
}
