import Carbon.HIToolbox
import Foundation

/// How keys are called, in the file and on screen. A key is a place on the keyboard, whatever the current layout has there.
enum KeyName {
    static let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
    static let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]

    private static let special: [(code: Int, name: String, symbol: String)] = [
        (kVK_LeftArrow, "left", "←"), (kVK_RightArrow, "right", "→"), (kVK_UpArrow, "up", "↑"), (kVK_DownArrow, "down", "↓"),
        (kVK_Return, "return", "↩"), (kVK_Tab, "tab", "⇥"), (kVK_Delete, "backspace", "⌫"), (kVK_ForwardDelete, "delete", "⌦"),
        (kVK_Escape, "escape", "⎋"), (kVK_Space, "space", localized("Space", "Пробел")),
        (kVK_Home, "home", "↖"), (kVK_End, "end", "↘"), (kVK_PageUp, "pageup", "⇞"), (kVK_PageDown, "pagedown", "⇟"),
    ] + functionKeys.enumerated().map { ($1, "f\($0 + 1)", "F\($0 + 1)") }

    private static let letters: [Int: String] = [
        kVK_ANSI_A: "a", kVK_ANSI_B: "b", kVK_ANSI_C: "c", kVK_ANSI_D: "d", kVK_ANSI_E: "e", kVK_ANSI_F: "f", kVK_ANSI_G: "g",
        kVK_ANSI_H: "h", kVK_ANSI_I: "i", kVK_ANSI_J: "j", kVK_ANSI_K: "k", kVK_ANSI_L: "l", kVK_ANSI_M: "m", kVK_ANSI_N: "n",
        kVK_ANSI_O: "o", kVK_ANSI_P: "p", kVK_ANSI_Q: "q", kVK_ANSI_R: "r", kVK_ANSI_S: "s", kVK_ANSI_T: "t", kVK_ANSI_U: "u",
        kVK_ANSI_V: "v", kVK_ANSI_W: "w", kVK_ANSI_X: "x", kVK_ANSI_Y: "y", kVK_ANSI_Z: "z", kVK_ANSI_0: "0",
        kVK_ANSI_Comma: "comma", kVK_ANSI_Period: "period", kVK_ANSI_Slash: "slash", kVK_ANSI_Semicolon: "semicolon",
        kVK_ANSI_Quote: "quote", kVK_ANSI_LeftBracket: "leftbracket", kVK_ANSI_RightBracket: "rightbracket",
        kVK_ANSI_Backslash: "backslash", kVK_ANSI_Minus: "minus", kVK_ANSI_Equal: "equal", kVK_ANSI_Grave: "grave",
    ].merging(digits.enumerated().map { ($1, String($0 + 1)) }) { first, _ in first }

    static func code(_ name: String) -> Int? {
        if name.hasPrefix("0x") { return Int(name.dropFirst(2), radix: 16) }
        return special.first { $0.name == name }?.code ?? letters.first { $0.value == name }?.key
    }

    static func name(_ code: Int) -> String {
        special.first { $0.code == code }?.name ?? letters[code] ?? "0x\(String(code, radix: 16))"
    }

    static func title(_ code: Int) -> String {
        special.first { $0.code == code }?.symbol ?? character(code)?.uppercased() ?? name(code)
    }

    // NOTE: of the layout with latin letters, as shortcuts are written everywhere in macOS.
    private static func character(_ code: Int) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }

        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var characters = [UniChar](repeating: 0, count: 4)
        var length = 0
        var deadKeys: UInt32 = 0
        let status = layout.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters)
        }

        let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return status == noErr && !text.isEmpty ? text : nil
    }
}
