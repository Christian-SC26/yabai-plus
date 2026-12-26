// NOTE: macOS has the arrow keys with ⌃, ⌃⇧ and ⌃⌥⇧ for itself.
extension KeyAction {
    static let groups: [(title: String, actions: [KeyAction])] = [
        (localized("Go to a window", "Перейти к окну"), [
            .init(id: "focus_left", title: localized("To the left", "Слева"), keys: "ctrl+alt+left",
                  effect: .commands([["window", "--focus", "west"], ["display", "--focus", "west"]]), repeats: true),
            .init(id: "focus_right", title: localized("To the right", "Справа"), keys: "ctrl+alt+right",
                  effect: .commands([["window", "--focus", "east"], ["display", "--focus", "east"]]), repeats: true),
            .init(id: "focus_up", title: localized("Above", "Выше"), help: localized("Or the previous one in a stack.", "Или предыдущее в стопке."), keys: "ctrl+alt+up",
                  effect: .commands([["window", "--focus", "north"], ["window", "--focus", "stack.prev"], ["display", "--focus", "north"]]), repeats: true),
            .init(id: "focus_down", title: localized("Below", "Ниже"), help: localized("Or the next one in a stack.", "Или следующее в стопке."), keys: "ctrl+alt+down",
                  effect: .commands([["window", "--focus", "south"], ["window", "--focus", "stack.next"], ["display", "--focus", "south"]]), repeats: true),
        ]),
        // NOTE: "prev" is on the right with scroll_reversed, and above in the accordion layout.
        (localized("Move the window", "Подвинуть окно"), [
            .init(id: "move_left", title: localized("To the left", "Влево"), help: localized("With its whole column in the scroll layout.", "В ленте вместе со всем столбцом."), keys: "ctrl+alt+cmd+left",
                  effect: .commands([["window", "--swap-column", "west"], ["window", "--swap", "west"], ["window", "--display", "west"]])),
            .init(id: "move_right", title: localized("To the right", "Вправо"), help: localized("With its whole column in the scroll layout.", "В ленте вместе со всем столбцом."), keys: "ctrl+alt+cmd+right",
                  effect: .commands([["window", "--swap-column", "east"], ["window", "--swap", "east"], ["window", "--display", "east"]])),
            .init(id: "move_up", title: localized("Up", "Вверх"), keys: "ctrl+alt+cmd+up",
                  effect: .commands([["window", "--swap", "north"], ["window", "--display", "north"]])),
            .init(id: "move_down", title: localized("Down", "Вниз"), keys: "ctrl+alt+cmd+down",
                  effect: .commands([["window", "--swap", "south"], ["window", "--display", "south"]])),
        ]),
        (localized("Change the window", "Изменить окно"), [
            .init(id: "zoom", title: localized("As large as the layout, or back", "На всю раскладку и обратно"), keys: "ctrl+alt+return",
                  effect: .commands([["window", "--toggle", "zoom-fullscreen"]])),
            .init(id: "peek", title: localized("Almost as large, or back", "Почти на всю и обратно"), help: localized("The next columns of the scroll layout still show.", "Соседние столбцы ленты остаются видны."), keys: "ctrl+alt+p",
                  effect: .commands([["window", "--toggle", "zoom-peek"]])),
            .init(id: "real_fullscreen", title: localized("Real fullscreen, or back", "Настоящий полный экран и обратно"),
                  effect: .commands([["window", "--toggle", "real-fullscreen"]])),
            .init(id: "float", title: localized("Out of the layout, or back", "Вынуть из раскладки или вернуть"), keys: "ctrl+alt+f",
                  effect: .commands([["window", "--toggle", "float"]])),
            .init(id: "column", title: localized("Into the previous column, or out", "В предыдущий столбец или из него"), help: localized("In the scroll layout.", "В ленте."), keys: "ctrl+alt+c",
                  effect: .commands([["window", "--toggle", "column"]])),
            .init(id: "accordion", title: localized("Column as an accordion, or back", "Столбец в аккордеон и обратно"), help: localized("In the scroll layout.", "В ленте."), keys: "ctrl+alt+a",
                  effect: .commands([["window", "--toggle", "column-accordion"]])),
            .init(id: "split", title: localized("Beside each other, or below", "Рядом или друг под другом"), help: localized("The window and its neighbor in the tiles.", "Окно и его сосед в плитке."),
                  effect: .commands([["window", "--toggle", "split"]])),
        ]),
        (localized("Spaces", "Пространства"), [
            .init(id: "space", title: localized("Go to a space", "Перейти в пространство"), keys: "ctrl+alt+1",
                  effect: .commands([["space", "--focus", "%"]]), isNumbered: true),
            .init(id: "to_space", title: localized("Send the window to a space", "Отправить окно в пространство"), keys: "ctrl+alt+cmd+1",
                  effect: .commands([["window", "--space", "%"]]), isNumbered: true),
            .init(id: "layout", title: localized("Next layout", "Следующая раскладка"), keys: "ctrl+alt+l", effect: .nextLayout),
            .init(id: "balance", title: localized("Give all windows the same room", "Поровну места всем окнам"), keys: "ctrl+alt+b",
                  effect: .commands([["space", "--balance"]])),
            .init(id: "settings", title: localized("Open these settings", "Открыть эти настройки"), keys: "ctrl+alt+comma", effect: .settings),
        ]),
    ]

    static let all = groups.flatMap(\.actions)
}
