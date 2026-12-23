struct Space: Decodable, Identifiable, Equatable {
    enum CodingKeys: String, CodingKey {
        case index, display, type, label
        case hasFocus = "has-focus"
    }

    let index: Int
    let display: Int
    let type: String
    let label: String
    let hasFocus: Bool

    var id: Int { index }

    /// What comes after `yabai-plus -m config` to change its layout.
    var layoutKey: String { "--space \(index) layout" }

    var name: String {
        label.isEmpty ? localized("Space \(index)", "Пространство \(index)") : label
    }
}
