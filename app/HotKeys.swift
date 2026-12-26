import Carbon.HIToolbox

/// Combinations that macOS passes to yabai+ wherever they are pressed. Of all other keys it sees nothing.
@MainActor
final class HotKeys {
    // NOTE: the function that Carbon calls can not keep anything.
    private static var current: HotKeys?
    private static let signature: OSType = 0x7961_622B

    private var references: [EventHotKeyRef] = []

    // NOTE: no id is used twice, as a key press can still be on its way when its combination is gone.
    private var actions: [UInt32: () -> Void] = [:]
    private var lastID: UInt32 = 0

    init() {
        Self.current = self
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr else { return status }

            let number = id.id
            MainActor.assumeIsolated { HotKeys.current?.actions[number]?() }
            return noErr
        }, 1, &pressed, nil, nil)
    }

    /// Returns whether macOS accepted it.
    @discardableResult
    func add(_ combination: KeyCombination, _ action: @escaping () -> Void) -> Bool {
        var reference: EventHotKeyRef?
        lastID += 1
        let id = EventHotKeyID(signature: Self.signature, id: lastID)
        let status = RegisterEventHotKey(UInt32(combination.code), combination.carbonModifiers, id, GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }

        references.append(reference)
        actions[lastID] = action
        return true
    }

    func removeAll() {
        references.forEach { UnregisterEventHotKey($0) }
        references = []
        actions = [:]
    }

    /// The combinations that are turned on in System Settings → Keyboard.
    static func ofSystem() -> [(code: Int, modifiers: UInt32)] {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let entries = list?.takeRetainedValue() as? [[String: Any]] else { return [] }

        let known = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        return entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled] as? Bool == true, let code = entry[kHISymbolicHotKeyCode] as? Int, let modifiers = entry[kHISymbolicHotKeyModifiers] as? UInt32 else { return nil }
            return (code, modifiers & known)
        }
    }
}
