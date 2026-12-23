/// The layouts of a space, as `yabai-plus -m config layout` names them.
enum Layout: String, CaseIterable, Identifiable {
    case bsp, stack, scroll, accordion, float

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bsp:       localized("Tiles", "Плитка")
        case .stack:     localized("Stack", "Стопка")
        case .scroll:    localized("Scroll", "Лента")
        case .accordion: localized("Accordion", "Аккордеон")
        case .float:     localized("Floating", "Свободно")
        }
    }

    var symbol: String {
        switch self {
        case .bsp:       "rectangle.split.2x2"
        case .stack:     "square.stack"
        case .scroll:    "rectangle.split.3x1"
        case .accordion: "rectangle.split.1x2"
        case .float:     "macwindow.on.rectangle"
        }
    }

    static var choices: [Setting.Choice] {
        allCases.map { .init(value: $0.rawValue, title: $0.title) }
    }
}
