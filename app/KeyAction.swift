import Foundation

/// Something that yabai+ can do with a key.
struct KeyAction: Identifiable {
    enum Effect {
        /// The first of these that works, as not all of them do in every layout.
        case commands([[String]])
        case nextLayout
        case settings
    }

    /// The name in the file.
    let id: String
    let title: String
    var help = ""
    /// What it has unless it is changed. Some have none.
    var keys: String?
    let effect: Effect
    /// Goes on for as long as the key is held.
    var repeats = false
    /// Nine of them: one for each digit, which takes the place of `%` in the commands.
    var isNumbered = false

    var combination: KeyCombination? {
        keys.flatMap { KeyCombination($0) }
    }

    func matches(_ search: String) -> Bool {
        [title, help].contains { $0.localizedStandardContains(search) }
    }
}
