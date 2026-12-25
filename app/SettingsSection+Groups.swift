// NOTE: every setting of `yabai-plus -m config` is here. A new one in src/message.c needs an entry.
extension SettingsSection {
    var groups: [SettingGroup] {
        switch self {
        case .tiling:     Self.tilingGroups
        case .row:        Self.rowGroups
        case .spaces:     Self.spacesGroups
        case .windows:    Self.windowsGroups
        case .look:       Self.lookGroups
        case .motion:     Self.motionGroups
        case .mouse:      Self.mouseGroups
        case .keys:       []
        case .fullscreen: Self.fullscreenGroups
        case .advanced:   Self.advancedGroups
        }
    }

    private static let modifiers: [Setting.Choice] = [
        .init(value: "cmd", title: "⌘ Command"),
        .init(value: "alt", title: "⌥ Option"),
        .init(value: "shift", title: "⇧ Shift"),
        .init(value: "ctrl", title: "⌃ Control"),
        .init(value: "fn", title: "fn"),
    ]

    private static let mouseActions: [Setting.Choice] = [
        .init(value: "move", title: localized("Move the window", "Двигать окно")),
        .init(value: "resize", title: localized("Resize the window", "Менять размер окна")),
    ]

    private static let visibility: [Setting.Choice] = [
        .init(value: "hide", title: localized("Hidden", "Скрыто")),
        .init(value: "hover", title: localized("At the edge", "При наведении на край")),
        .init(value: "show", title: localized("Visible", "Видно")),
    ]

    private static let tilingGroups: [SettingGroup] = [
        .init(title: localized("Layout", "Раскладка"), settings: [
            .init(key: "layout",
                  title: localized("Default layout", "Раскладка по умолчанию"),
                  help: localized("For spaces that have no layout of their own.", "Для пространств, у которых нет своей раскладки."),
                  control: .choice(Layout.choices)),
            .init(key: "auto_balance",
                  title: localized("Keep windows equal", "Выравнивать окна"),
                  help: localized("Gives all windows the same room whenever one is added or removed.", "Делит место поровну, когда окно появляется или закрывается."),
                  control: .choice([
                      .init(value: "off", title: localized("Off", "Нет")),
                      .init(value: "on", title: localized("Width and height", "По ширине и высоте")),
                      .init(value: "x-axis", title: localized("Along the x-axis", "По оси X")),
                      .init(value: "y-axis", title: localized("Along the y-axis", "По оси Y")),
                  ])),
            .init(key: "window_zoom_persist",
                  title: localized("Keep zoomed windows zoomed", "Сохранять увеличение окна"),
                  help: localized("A zoomed window stays so when the layout changes.", "Увеличенное окно остаётся таким, когда раскладка меняется."),
                  control: .toggle),
        ]),
        .init(title: localized("Gaps", "Отступы"), settings: [
            .init(key: "window_gap",
                  title: localized("Between windows", "Между окнами"),
                  help: "",
                  control: .points(0...100)),
            .init(key: "top_padding",
                  title: localized("Top edge", "Сверху"),
                  help: "",
                  control: .points(0...200)),
            .init(key: "bottom_padding",
                  title: localized("Bottom edge", "Снизу"),
                  help: "",
                  control: .points(0...200)),
            .init(key: "left_padding",
                  title: localized("Left edge", "Слева"),
                  help: "",
                  control: .points(0...200)),
            .init(key: "right_padding",
                  title: localized("Right edge", "Справа"),
                  help: "",
                  control: .points(0...200)),
        ]),
        .init(title: localized("New windows", "Новые окна"), settings: [
            .init(key: "window_insertion_point",
                  title: localized("Split", "Делить"),
                  help: localized("The window that makes room for a new one.", "Окно, которое уступает место новому."),
                  control: .choice([
                      .init(value: "focused", title: localized("The focused window", "Окно в фокусе")),
                      .init(value: "first", title: localized("The first window", "Первое окно")),
                      .init(value: "last", title: localized("The last window", "Последнее окно")),
                  ])),
            .init(key: "window_placement",
                  title: localized("Place the new window", "Ставить новое окно"),
                  help: "",
                  control: .choice([
                      .init(value: "first_child", title: localized("Left or above", "Слева или сверху")),
                      .init(value: "second_child", title: localized("Right or below", "Справа или снизу")),
                  ])),
            .init(key: "split_type",
                  title: localized("Direction of the split", "Направление деления"),
                  help: "",
                  control: .choice([
                      .init(value: "auto", title: localized("Automatic", "Автоматически")),
                      .init(value: "vertical", title: localized("Side by side", "Рядом")),
                      .init(value: "horizontal", title: localized("One above the other", "Друг под другом")),
                  ])),
            .init(key: "split_algorithm",
                  title: localized("Automatic direction", "Автоматическое направление"),
                  help: localized("How the direction is chosen when it is automatic.", "Как выбирается направление, если оно автоматическое."),
                  control: .choice([
                      .init(value: "longest_side", title: localized("Longer side", "Длинная сторона")),
                      .init(value: "shortest_side", title: localized("Shorter side", "Короткая сторона")),
                      .init(value: "alternate_axis", title: localized("Alternate", "По очереди")),
                      .init(value: "spiral", title: localized("Spiral", "Спираль")),
                      .init(value: "golden", title: localized("Golden ratio", "Золотое сечение")),
                  ])),
            .init(key: "split_ratio",
                  title: localized("Share of the first window", "Доля первого окна"),
                  help: "",
                  control: .fraction(0.1...0.9)),
        ]),
    ]

    private static let rowGroups: [SettingGroup] = [
        .init(title: localized("Scroll", "Лента"), settings: [
            .init(key: "scroll_column_width",
                  title: localized("Width of a column", "Ширина колонки"),
                  help: localized("As a share of the space. A column that you resize keeps its own width.", "Доля ширины пространства. Колонка, которую вы растянули, сохраняет свою ширину."),
                  control: .fraction(0.1...0.9)),
            .init(key: "scroll_peek_width",
                  title: localized("Visible part of the next column", "Видимый край следующей колонки"),
                  help: "",
                  control: .points(0...200)),
            .init(key: "scroll_reversed",
                  title: localized("Reverse the order", "Обратный порядок"),
                  help: localized("New columns are added on the left.", "Новые колонки добавляются слева."),
                  control: .toggle),
            .init(key: "scroll_edge_switch",
                  title: localized("Switch columns at screen edges", "Переключать колонки у краёв экрана"),
                  help: localized("Push the pointer against the left or right outer edge of the display to switch to the next column. Corners and edges next to another display are skipped.", "Толкните курсор в левый или правый внешний край экрана, чтобы перейти к соседней колонке. Углы и стыки с другим дисплеем пропускаются."),
                  control: .toggle),
        ]),
        .init(title: localized("Accordion", "Аккордеон"), settings: [
            .init(key: "accordion_ribbon_width",
                  title: localized("Height of a folded window", "Высота свёрнутого окна"),
                  help: "",
                  control: .points(0...120)),
        ]),
        .init(title: localized("Moving through windows", "Переход по окнам"), settings: [
            .init(key: "focus_loop",
                  title: localized("Go around at the ends", "Переходить по кругу"),
                  help: localized("After the last window comes the first one.", "После последнего окна идёт первое."),
                  control: .toggle),
            .init(key: "mouse_scroll_modifier",
                  title: localized("Scroll the windows while holding", "Листать окна, удерживая"),
                  help: localized("With the trackpad or the mouse wheel. Applications do not scroll while the key is held.", "Трекпадом или колесом мыши. Пока клавиша нажата, программы не прокручиваются."),
                  control: .choice([.init(value: "none", title: localized("Off", "Выключено"))] + modifiers)),
            .init(key: "mouse_scroll_snap",
                  title: localized("Stop at a column", "Останавливаться на колонке"),
                  help: localized("Otherwise columns stay wherever the fingers let them go.", "Иначе колонки остаются там, где вы их отпустили."),
                  control: .toggle),
        ]),
    ]

    private static let spacesGroups: [SettingGroup] = [
        .init(title: localized("Displays", "Дисплеи"), settings: [
            .init(key: "window_origin_display",
                  title: localized("Open new windows on", "Открывать новые окна на"),
                  help: "",
                  control: .choice([
                      .init(value: "default", title: localized("The display macOS chooses", "Дисплее, который выберет macOS")),
                      .init(value: "focused", title: localized("The display with focus", "Дисплее в фокусе")),
                      .init(value: "cursor", title: localized("The display with the mouse", "Дисплее с курсором")),
                  ])),
            .init(key: "display_arrangement_order",
                  title: localized("Order of displays", "Порядок дисплеев"),
                  help: localized("Gives displays their numbers in commands and key bindings.", "По нему дисплеи получают номера в командах и сочетаниях клавиш."),
                  control: .choice([
                      .init(value: "default", title: localized("As in macOS", "Как в macOS")),
                      .init(value: "vertical", title: localized("Top to bottom", "Сверху вниз")),
                      .init(value: "horizontal", title: localized("Left to right", "Слева направо")),
                  ])),
            .init(key: "external_bar",
                  title: localized("Room for another menu bar", "Место для сторонней панели"),
                  help: localized("Keeps the top and the bottom free, for SketchyBar for example.", "Оставляет свободным верх и низ, например для SketchyBar."),
                  control: .bar),
        ]),
        .init(title: localized("Switching spaces", "Переключение пространств"), settings: [
            .init(key: "skip_window_focus_animation",
                  title: localized("Skip the animation of macOS", "Пропускать анимацию macOS"),
                  help: localized("When a window on another space gets focus. Only without the scripting addition.", "Когда фокус получает окно на другом пространстве. Только без дополнения для Dock."),
                  control: .toggle),
            .init(key: "space_gesture_natural_scrolling",
                  title: localized("Natural scrolling", "Естественная прокрутка"),
                  help: localized("Direction of the swipe that switches spaces without the scripting addition.", "Направление жеста, которым переключаются пространства без дополнения для Dock."),
                  control: .choice([
                      .init(value: "auto", title: localized("As in macOS", "Как в macOS")),
                      .init(value: "on", title: localized("On", "Включена")),
                      .init(value: "off", title: localized("Off", "Выключена")),
                  ])),
        ]),
    ]

    private static let windowsGroups: [SettingGroup] = [
        .init(title: localized("Tabs and layers", "Вкладки и слои"), settings: [
            .init(key: "window_native_tabs",
                  title: localized("Keep tabs in one tile", "Держать вкладки в одной плитке"),
                  help: localized("For the tabs of macOS, as in Finder, Terminal and Ghostty.", "Для вкладок macOS, как в Finder, Терминале и Ghostty."),
                  control: .toggle),
            .init(key: "float_layer",
                  title: localized("Floating windows in front", "Плавающие окна поверх остальных"),
                  help: "",
                  control: .choice([
                      .init(value: "above", title: localized("Always", "Всегда")),
                      .init(value: "focused", title: localized("Only with focus", "Только в фокусе")),
                  ]),
                  needsScriptingAddition: true),
        ]),
        .init(title: localized("Size limits", "Ограничения размера"), settings: [
            .init(key: "window_size_constraints",
                  title: localized("Respect the limits of windows", "Учитывать ограничения окон"),
                  help: localized("A window that needs more room takes it from its neighbour instead of covering it.", "Окно, которому нужно больше места, берёт его у соседа, а не перекрывает его."),
                  control: .toggle),
            .init(key: "window_size_learning",
                  title: localized("Learn limits that are not reported", "Запоминать скрытые ограничения"),
                  help: localized("For windows that do not get smaller, but do not say so.", "Для окон, которые не сжимаются, но не сообщают об этом."),
                  control: .toggle),
            .init(key: "window_size_steps",
                  title: localized("Follow windows that resize in steps", "Подстраиваться под шаг размера"),
                  help: localized("Such as terminals, which only show whole lines.", "Например, терминалы показывают только целые строки."),
                  control: .toggle),
            .init(key: "window_size_overflow",
                  title: localized("When windows do not fit", "Если окна не помещаются"),
                  help: "",
                  control: .choice([
                      .init(value: "overlap", title: localized("Overlap them", "Перекрывать друг друга")),
                      .init(value: "float", title: localized("Float the last one", "Последнее сделать плавающим")),
                  ])),
        ]),
    ]

    private static let lookGroups: [SettingGroup] = [
        .init(title: localized("Shadow and opacity", "Тень и прозрачность"), settings: [
            .init(key: "window_shadow",
                  title: localized("Window shadows", "Тени окон"),
                  help: "",
                  control: .choice([
                      .init(value: "on", title: localized("All windows", "У всех окон")),
                      .init(value: "float", title: localized("Floating windows", "У плавающих")),
                      .init(value: "off", title: localized("None", "Нет")),
                  ]),
                  needsScriptingAddition: true),
            .init(key: "window_opacity",
                  title: localized("Dim windows without focus", "Приглушать окна без фокуса"),
                  help: "",
                  control: .toggle,
                  needsScriptingAddition: true),
            .init(key: "active_window_opacity",
                  title: localized("Opacity with focus", "Непрозрачность в фокусе"),
                  help: "",
                  control: .fraction(0.05...1),
                  needsScriptingAddition: true),
            .init(key: "normal_window_opacity",
                  title: localized("Opacity without focus", "Непрозрачность без фокуса"),
                  help: "",
                  control: .fraction(0.05...1),
                  needsScriptingAddition: true),
            .init(key: "window_opacity_duration",
                  title: localized("Transition", "Длительность перехода"),
                  help: "",
                  control: .seconds,
                  needsScriptingAddition: true),
            .init(key: "menubar_opacity",
                  title: localized("Menu bar opacity", "Непрозрачность строки меню"),
                  help: localized("At 0% the menu bar is gone, and can not be clicked.", "При 0% строка меню исчезает, и нажать на неё нельзя."),
                  control: .fraction(0...1)),
        ]),
        .init(title: localized("Hints", "Подсказки"), settings: [
            .init(key: "insert_feedback_color",
                  title: localized("Colour of the drop area", "Цвет места вставки"),
                  help: localized("Shows where a window goes while you drag it.", "Показывает, куда встанет окно, когда вы его тащите."),
                  control: .color),
            .init(key: "stack_indicator",
                  title: localized("Mark stacks", "Отмечать стопки"),
                  help: localized("Shows the windows of a stack in the gap beside it, which has to be 8 points wide.", "Показывает окна стопки в отступе рядом с ней. Он должен быть не уже 8 пунктов."),
                  control: .toggle),
            .init(key: "stack_indicator_style",
                  title: localized("Style of the mark", "Вид отметки"),
                  help: "",
                  control: .choice([
                      .init(value: "bar", title: localized("Lines", "Полоски")),
                      .init(value: "icons", title: localized("Icons", "Значки программ")),
                  ])),
            .init(key: "stack_indicator_position",
                  title: localized("Position of the mark", "Положение отметки"),
                  help: "",
                  control: .choice([
                      .init(value: "top", title: localized("Top", "Сверху")),
                      .init(value: "middle", title: localized("Middle", "Посередине")),
                      .init(value: "bottom", title: localized("Bottom", "Снизу")),
                  ])),
        ]),
    ]

    private static let motionGroups: [SettingGroup] = [
        .init(title: localized("Duration", "Длительность"), settings: [
            .init(key: "window_animation_duration",
                  title: localized("Windows", "Окна"),
                  help: localized("When windows change places or size.", "Когда окна меняются местами или меняют размер."),
                  control: .seconds,
                  needsScriptingAddition: true),
            .init(key: "layout_animation_duration",
                  title: localized("Scroll and accordion", "Лента и аккордеон"),
                  help: "",
                  control: .seconds,
                  needsScriptingAddition: true),
            .init(key: "space_animation_duration",
                  title: localized("Spaces", "Пространства"),
                  help: localized("When you switch to another space with a key or a command.", "Когда вы переходите на другое пространство клавишей или командой."),
                  control: .seconds,
                  needsScriptingAddition: true),
        ]),
        .init(title: localized("Style", "Вид"), settings: [
            .init(key: "space_animation",
                  title: localized("Switching spaces", "Смена пространства"),
                  help: "",
                  control: .choice([
                      .init(value: "slide", title: localized("Slide", "Сдвиг")),
                      .init(value: "fade", title: localized("Fade", "Растворение")),
                  ]),
                  needsScriptingAddition: true),
        ]),
    ]

    private static let mouseGroups: [SettingGroup] = [
        .init(title: localized("Focus", "Фокус"), settings: [
            .init(key: "focus_follows_mouse",
                  title: localized("Focus follows the mouse", "Фокус следует за мышью"),
                  help: "",
                  control: .choice([
                      .init(value: "off", title: localized("Off", "Нет")),
                      .init(value: "autofocus", title: localized("Focus the window", "Давать окну фокус")),
                      .init(value: "autoraise", title: localized("Focus and raise it", "Давать фокус и поднимать")),
                  ])),
            .init(key: "focus_follows_mouse_delay",
                  title: localized("Delay before switching focus", "Задержка перед переключением фокуса"),
                  help: localized("How long the pointer must stay over another window before focus moves to it. 0 switches immediately.", "Сколько курсор должен задержаться на другом окне, прежде чем фокус перейдёт на него. 0 — мгновенно."),
                  control: .seconds),
            .init(key: "mouse_follows_focus",
                  title: localized("The mouse follows focus", "Мышь следует за фокусом"),
                  help: localized("Puts the pointer in the middle of the window that gets focus.", "Ставит курсор в середину окна, которое получило фокус."),
                  control: .toggle),
        ]),
        .init(title: localized("Dragging", "Перетаскивание"), settings: [
            .init(key: "mouse_modifier",
                  title: localized("Drag windows anywhere while holding", "Тащить окно за любое место, удерживая"),
                  help: "",
                  control: .choice(modifiers)),
            .init(key: "mouse_action1",
                  title: localized("Left button", "Левая кнопка"),
                  help: "",
                  control: .choice(mouseActions)),
            .init(key: "mouse_action2",
                  title: localized("Right button", "Правая кнопка"),
                  help: "",
                  control: .choice(mouseActions)),
            .init(key: "mouse_drop_action",
                  title: localized("Drop in the middle of a window", "Бросить на середину другого окна"),
                  help: "",
                  control: .choice([
                      .init(value: "swap", title: localized("Swap both", "Поменять местами")),
                      .init(value: "stack", title: localized("Stack them", "Сложить в стопку")),
                  ])),
            .init(key: "mouse_bsp_live_resize",
                  title: localized("Resize neighbours at once", "Сразу менять размер соседей"),
                  help: localized("Otherwise they follow when you let go.", "Иначе они подстроятся, когда вы отпустите кнопку."),
                  control: .toggle),
        ]),
    ]

    private static let fullscreenGroups: [SettingGroup] = [
        .init(title: localized("While a window fills the display", "Пока окно занимает весь дисплей"), settings: [
            .init(key: "real_fullscreen_menubar",
                  title: localized("Menu bar", "Строка меню"),
                  help: localized("macOS hides it only together with the Dock.", "macOS скрывает её только вместе с Dock."),
                  control: .choice(visibility)),
            .init(key: "real_fullscreen_dock",
                  title: "Dock",
                  help: "",
                  control: .choice(visibility)),
            .init(key: "real_fullscreen_titlebar",
                  title: localized("Keep the title bar", "Оставлять заголовок окна"),
                  help: "",
                  control: .toggle),
            .init(key: "real_fullscreen_new_window",
                  title: localized("When another window gets focus", "Когда фокус получает другое окно"),
                  help: "",
                  control: .choice([
                      .init(value: "legacy", title: localized("Leave it behind", "Оставить его позади")),
                      .init(value: "suspend", title: localized("Pause fullscreen", "Приостановить полный экран")),
                      .init(value: "above", title: localized("Show a new one in front", "Показать новое поверх")),
                  ])),
        ]),
    ]

    private static let advancedGroups: [SettingGroup] = [
        .init(title: localized("Diagnostics", "Диагностика"), settings: [
            .init(key: "debug_output",
                  title: localized("Write a detailed log", "Вести подробный журнал"),
                  help: "",
                  control: .toggle),
        ]),
    ]
}
