import AppKit
import Carbon.HIToolbox

/// A key with its modifiers, such as `ctrl+alt+left`.
struct KeyCombination: Equatable {
    private static let modifiers: [(flag: NSEvent.ModifierFlags, name: String, symbol: String, carbon: Int)] = [
        (.control, "ctrl", "⌃", controlKey), (.option, "alt", "⌥", optionKey), (.shift, "shift", "⇧", shiftKey), (.command, "cmd", "⌘", cmdKey),
    ]

    let code: Int
    let flags: NSEvent.ModifierFlags

    init(code: Int, flags: NSEvent.ModifierFlags) {
        self.code = code
        self.flags = flags.intersection([.control, .option, .shift, .command])
    }

    init?(_ text: String) {
        var names = text.split(separator: "+").map(String.init)
        guard let name = names.popLast(), let code = KeyName.code(name) else { return nil }

        let known = Self.modifiers.filter { names.contains($0.name) }
        guard known.count == names.count else { return nil }
        self.init(code: code, flags: known.reduce(into: []) { $0.insert($1.flag) })
    }

    /// Whether it can be used everywhere without getting in the way of typing.
    var isUsable: Bool {
        !flags.isDisjoint(with: [.control, .option, .command]) || KeyName.functionKeys.contains(code)
    }

    var text: String {
        (used.map(\.name) + [KeyName.name(code)]).joined(separator: "+")
    }

    var title: String {
        used.map(\.symbol).joined() + KeyName.title(code)
    }

    var carbonModifiers: UInt32 {
        UInt32(used.reduce(0) { $0 | $1.carbon })
    }

    private var used: [(flag: NSEvent.ModifierFlags, name: String, symbol: String, carbon: Int)] {
        Self.modifiers.filter { flags.contains($0.flag) }
    }
}
