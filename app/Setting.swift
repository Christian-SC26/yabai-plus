struct Setting: Identifiable {
    struct Choice: Identifiable {
        let value: String
        let title: String

        var id: String { value }
    }

    enum Control {
        case toggle
        case choice([Choice])
        case points(ClosedRange<Double>)
        case fraction(ClosedRange<Double>)
        case seconds
        case color
        case bar
    }

    /// The name after `yabai-plus -m config`.
    let key: String
    let title: String
    let help: String
    let control: Control
    var needsScriptingAddition = false

    var id: String { key }

    func matches(_ search: String) -> Bool {
        [key, title, help].contains { $0.localizedStandardContains(search) }
    }
}
