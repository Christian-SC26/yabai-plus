import AppKit
import Carbon.HIToolbox
import Observation

/// The key bindings of yabai+. They are off until somebody turns them on, as many have a program of their own for this.
///
/// What differs from the defaults is kept in the file `keys` beside `yabairc`, such as `zoom ctrl+alt+return`.
@MainActor
@Observable
final class KeyBindings {
    private static let header = [
        localized("# Key bindings of yabai+, changed in its settings.", "# Сочетания клавиш yabai+, изменённые в настройках."),
        localized("# Remove a line to go back to the default. \"none\" is for no key at all.", "# Удалите строку, чтобы вернуть исходное. «none» значит без сочетания."),
    ]
    private static let enabled = "enabled"
    private static let none = "none"

    private var file: SettingsFile

    /// The action that waits for its keys.
    private(set) var recorded: String?

    /// Actions whose keys something else has.
    private(set) var conflicts: Set<String> = []

    @ObservationIgnored private var hotKeys: HotKeys?
    @ObservationIgnored private var perform: ((KeyAction.Effect) -> Void)?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var repetition: Task<Void, Never>?

    init(url: URL) {
        file = SettingsFile(url: url, header: Self.header)
    }

    /// `perform` does what is not a command.
    func start(perform: @escaping (KeyAction.Effect) -> Void) {
        self.perform = perform
        hotKeys = HotKeys()
        register()
    }

    var isEnabled: Bool {
        get { file[Self.enabled] == "on" }
        set {
            file[Self.enabled] = newValue ? "on" : nil
            apply()
        }
    }

    var hasChanges: Bool {
        KeyAction.all.contains(where: isChanged)
    }

    func isChanged(_ action: KeyAction) -> Bool {
        file[action.id] != nil
    }

    func combination(of action: KeyAction) -> KeyCombination? {
        file[action.id].map { KeyCombination($0) } ?? action.combination
    }

    func reset(_ action: KeyAction) {
        set(action, action.combination)
    }

    func resetAll() {
        KeyAction.all.forEach { file[$0.id] = nil }
        apply()
    }

    /// Whoever had the same keys loses them.
    func set(_ action: KeyAction, _ combination: KeyCombination?) {
        if let combination {
            for other in KeyAction.all where other.id != action.id && overlaps(other, action, combination) {
                file[other.id] = other.combination == nil ? nil : Self.none
            }
        }
        file[action.id] = combination == action.combination ? nil : combination?.text ?? Self.none
        apply()
    }

    private func overlaps(_ other: KeyAction, _ action: KeyAction, _ combination: KeyCombination) -> Bool {
        guard let taken = self.combination(of: other) else { return false }
        let own = all(action, combination)
        return all(other, taken).contains(where: own.contains)
    }

    /// The nine of a numbered action, or the only one.
    private func all(_ action: KeyAction, _ combination: KeyCombination) -> [KeyCombination] {
        action.isNumbered ? KeyName.digits.map { KeyCombination(code: $0, flags: combination.flags) } : [combination]
    }

    // MARK: Recording

    func record(_ action: KeyAction) {
        stopRecording()
        recorded = action.id

        // NOTE: or a combination that is in use already does what it is for, instead of getting here.
        hotKeys?.removeAll()

        // NOTE: a click on a button leaves the focus in the search field. If a field has it later on, it was clicked since then.
        NSApp.keyWindow?.makeFirstResponder(nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let combination = KeyCombination(code: Int(event.keyCode), flags: event.modifierFlags)
            let isTaken = MainActor.assumeIsolated {
                guard let self, !(NSApp.keyWindow?.firstResponder is NSText) else {
                    self?.stopRecording()
                    return false
                }
                self.take(combination, for: action)
                return true
            }
            return isTaken ? nil : event
        }
    }

    func stopRecording() {
        guard recorded != nil else { return }
        recorded = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        register()
    }

    private func take(_ combination: KeyCombination, for action: KeyAction) {
        if combination.flags.isEmpty, combination.code == kVK_Escape {
            stopRecording()
        } else if combination.flags.isEmpty, combination.code == kVK_Delete || combination.code == kVK_ForwardDelete {
            stopRecording()
            set(action, nil)
        } else if combination.isUsable, !action.isNumbered || KeyName.digits.contains(combination.code) {
            stopRecording()
            set(action, action.isNumbered ? KeyCombination(code: kVK_ANSI_1, flags: combination.flags) : combination)
        } else {
            NSSound.beep()
        }
    }

    // MARK: Using them

    private func apply() {
        // NOTE: or the hot keys would be back while a combination is still awaited.
        stopRecording()

        do {
            try file.save()
        } catch {
            NSSound.beep()
        }
        register()
    }

    private func register() {
        guard let hotKeys else { return }
        hotKeys.removeAll()
        conflicts = []
        guard isEnabled else { return }

        let system = HotKeys.ofSystem()
        for action in KeyAction.all {
            guard let combination = combination(of: action) else { continue }
            for (index, key) in all(action, combination).enumerated() {
                let isAccepted = hotKeys.add(key) { [weak self] in self?.press(action, key, number: index + 1) }
                if !isAccepted || system.contains(where: { $0.code == key.code && $0.modifiers == key.carbonModifiers }) {
                    conflicts.insert(action.id)
                }
            }
        }
    }

    private func press(_ action: KeyAction, _ key: KeyCombination, number: Int) {
        repetition?.cancel()
        guard case .commands(let commands) = action.effect else {
            perform?(action.effect)
            return
        }

        let numbered = commands.map { $0.map { $0 == "%" ? String(number) : $0 } }
        repetition = Task {
            await Daemon.shared.sendFirst(of: numbered)
            guard action.repeats else { return }

            // NOTE: macOS says that a hot key was pressed only once. Windows can not follow as fast as letters can.
            try? await Task.sleep(for: .seconds(NSEvent.keyRepeatDelay))
            while !Task.isCancelled, Self.isHeld(key) {
                await Daemon.shared.sendFirst(of: numbered)
                try? await Task.sleep(for: .seconds(max(NSEvent.keyRepeatInterval, 0.12)))
            }
        }
    }

    private static func isHeld(_ key: KeyCombination) -> Bool {
        CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(key.code)) && NSEvent.modifierFlags.isSuperset(of: key.flags)
    }
}
