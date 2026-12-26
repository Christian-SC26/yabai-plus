import SwiftUI

/// One window of the example: what it is part of, and what can be tried with it.
struct ExampleTile {
    /// How it joins the windows that are there already.
    enum Place {
        case column, below, stacked
    }

    let color: Color
    /// Black or white, whichever can be read on the color.
    let textColor: Color
    var place = Place.column
    let title: String
    let text: String
    /// What the button does, which is also shown as a command. The last window has none, its button ends the example.
    var command: [String] = []
    let button: String
    /// What is done with the window once it is in its place.
    var setup: [String] = []

    static let all: [ExampleTile] = [
        .init(color: color(0xE0231A), textColor: .white,
              title: localized("A row of windows", "Лента окон"),
              text: localized("Each window is a column, and the row goes on past the edges of the display. Go along it with → and ←.", "Каждое окно стоит в своём столбце, и ряд продолжается за краями экрана. Ходите по нему клавишами → и ←."),
              command: ["--focus", "east"], button: localized("Next", "Дальше")),

        .init(color: color(0x0A6CFF), textColor: .white,
              title: localized("Two in one column", "Два в столбце"),
              text: localized("They share the height. Go between them with ↓ and ↑.", "Они делят высоту. Переходите между ними клавишами ↓ и ↑."),
              command: ["--toggle", "column-accordion"], button: localized("Accordion, or back", "В аккордеон и обратно")),
        .init(color: color(0xFFD60A), textColor: .black, place: .below,
              title: localized("Two in one column", "Два в столбце"),
              text: localized("This one can leave the column and come back.", "Это окно может выйти из столбца и вернуться."),
              command: ["--toggle", "column"], button: localized("Out, or back in", "Выйти или вернуться")),

        .init(color: color(0x30D158), textColor: .black,
              title: localized("Accordion", "Аккордеон"), text: accordion,
              command: ["--toggle", "column-accordion"], button: localized("Share the height, or back", "Поровну и обратно")),
        .init(color: color(0xA63DE8), textColor: .white, place: .below,
              title: localized("Accordion", "Аккордеон"), text: accordion,
              command: ["--toggle", "column-accordion"], button: localized("Share the height, or back", "Поровну и обратно")),
        .init(color: color(0xFF9F0A), textColor: .black, place: .below,
              title: localized("Accordion", "Аккордеон"), text: accordion,
              command: ["--toggle", "column-accordion"], button: localized("Share the height, or back", "Поровну и обратно"),
              setup: ["--toggle", "column-accordion"]),

        .init(color: color(0x00C7BE), textColor: .black,
              title: localized("Almost the whole display", "Почти на весь экран"),
              text: localized("The columns beside it still show at the sides.", "По бокам видно соседние столбцы."),
              command: ["--toggle", "zoom-peek"], button: localized("Narrow, or wide", "Сузить или расширить"),
              setup: ["--toggle", "zoom-peek"]),

        .init(color: color(0xD91C78), textColor: .white,
              title: localized("Three in one column", "Три в столбце"),
              text: localized("A column moves with all its windows.", "Столбец переезжает со всеми окнами."),
              command: ["--swap-column", "west"], button: localized("To the left", "Влево")),
        .init(color: color(0xB4EC1E), textColor: .black, place: .below,
              title: localized("Three in one column", "Три в столбце"),
              text: localized("Any column can be an accordion.", "Аккордеоном может стать любой столбец."),
              command: ["--toggle", "column-accordion"], button: localized("Accordion, or back", "В аккордеон и обратно")),
        .init(color: color(0x5250E0), textColor: .white, place: .below,
              title: localized("Three in one column", "Три в столбце"),
              text: localized("A column moves with all its windows.", "Столбец переезжает со всеми окнами."),
              command: ["--swap-column", "east"], button: localized("To the right", "Вправо")),

        .init(color: color(0x9A5B2E), textColor: .white,
              title: localized("Stack", "Стопка"), text: stack,
              command: ["--focus", "stack.next"], button: localized("The other window", "Другое окно")),
        .init(color: color(0x64D2FF), textColor: .black, place: .stacked,
              title: localized("Stack", "Стопка"), text: stack,
              command: ["--focus", "stack.prev"], button: localized("The other window", "Другое окно")),

        .init(color: color(0xF5F5F7), textColor: .black,
              title: localized("The end of the row", "Конец ленты"),
              text: localized("The example goes away together with its space, and your own windows are where you left them. The layout of a space is in the menu bar, everything else in the settings.", "Пример исчезнет вместе со своим пространством, а ваши окна останутся там, где были. Раскладка пространства меняется в строке меню, остальное в настройках."),
              button: localized("End the Example", "Завершить пример")),
    ]

    private static let accordion = localized("The window you are in is expanded, and a strip of the others stays in view. Use ↓ and ↑, or click a strip.", "Окно, в котором вы находитесь, раскрыто, а от остальных видны полоски. Нажимайте ↓ и ↑ или щёлкните полоску.")
    private static let stack = localized("Two windows in the same place, one on top of the other. Change between them with ↓ and ↑.", "Два окна на одном месте, одно поверх другого. Меняйте их клавишами ↓ и ↑.")

    private static func color(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
