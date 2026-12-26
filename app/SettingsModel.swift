import Foundation
import Observation

@MainActor
@Observable
final class SettingsModel {
    private(set) var spaces: [Space] = []
    private(set) var hasScriptingAddition = true
    var failure: String?

    // NOTE: what the window shows. @State is a macro that comes with Xcode only, and this builds with the command line tools.
    var section: SettingsSection? = .tiling {
        didSet {
            keys.stopRecording()
            guard let section else { return }
            lastSection = section
            search = ""
        }
    }

    // NOTE: no section is selected during a search, so that a click on any of them ends it.
    var search = "" {
        didSet {
            keys.stopRecording()
            if !search.isEmpty {
                section = nil
            } else if section == nil {
                section = lastSection
            }
        }
    }

    private(set) var lastSection = SettingsSection.tiling
    var asksToReset = false

    /// Whether yabai+ is in the menu bar. macOS keeps it, as the icon can also be dragged out of there.
    var showsIcon = true {
        didSet { if showsIcon != oldValue { showIcon?(showsIcon) } }
    }
    @ObservationIgnored var showIcon: ((Bool) -> Void)?

    /// Where the command for the terminal is, if it is installed.
    private(set) var commandLink = TerminalCommand.link

    private var isEnabledAtLogin = true
    var startsAtLogin: Bool {
        get { isEnabledAtLogin }
        set {
            isEnabledAtLogin = newValue
            Task { await Self.setStartsAtLogin(newValue) }
        }
    }

    /// What the daemon uses now, by the key of the setting.
    private var values: [String: String] = [:]

    /// What it used before the app changed it: what `yabairc` says, or the default. While the app has changed the default
    /// layout, this also has the layout of each space from before that.
    private var originals: [String: String] = [:]

    private var file: SettingsFile

    // NOTE: a slider changes faster than windows can follow. While one value is on its way, only the last one waits.
    @ObservationIgnored private var waiting: [String: String] = [:]
    @ObservationIgnored private var sending: Set<String> = []
    @ObservationIgnored private var saving: Task<Void, Never>?

    let keys: KeyBindings

    init(configFile: URL) {
        let folder = configFile.deletingLastPathComponent()
        file = SettingsFile(url: folder.appending(path: "settings"))
        keys = KeyBindings(url: folder.appending(path: "keys"))
    }

    var hasFailure: Bool {
        get { failure != nil }
        set { if !newValue { failure = nil } }
    }

    var fileURL: URL { file.url }
    var hasChanges: Bool { !file.entries.isEmpty }

    /// Applies what was saved, after `yabairc` has run.
    func applySavedSettings() async {
        // NOTE: all of them are read first, as the default layout also changes the one of spaces.
        let entries = file.entries
        await loadSpaces()
        rememberLayouts()
        for entry in entries {
            originals[entry.key] = await read(entry.key)
        }
        for entry in entries {
            // NOTE: a space can be missing for now, for example because its display is. That is no reason to forget its layout.
            _ = try? await Daemon.shared.send(Self.arguments(entry.key) + [entry.value])
        }
    }

    /// Reads everything, as settings can change from the command line at any time.
    func load() async {
        await load(SettingsSection.allCases.flatMap(\.groups).flatMap(\.settings).map(\.key))
        hasScriptingAddition = await Daemon.shared.hasScriptingAddition()
        isEnabledAtLogin = await Self.readStartsAtLogin()
        commandLink = TerminalCommand.link
    }

    func installCommand() async {
        do {
            try await TerminalCommand.install()
        } catch let error as TerminalCommand.Failure {
            failure = error.message
        } catch {
            failure = error.localizedDescription
        }
        commandLink = TerminalCommand.link
    }

    @concurrent
    private static func readStartsAtLogin() async -> Bool {
        app_starts_at_login()
    }

    @concurrent
    private static func setStartsAtLogin(_ isEnabled: Bool) async {
        app_set_starts_at_login(isEnabled)
    }

    func load(_ keys: [String]) async {
        for key in keys {
            let value = await read(key)
            if !sending.contains(key) { values[key] = value }
        }
        await loadSpaces()
    }

    private func loadSpaces() async {
        spaces = (try? await Daemon.shared.spaces()) ?? []
        for space in spaces where !sending.contains(space.layoutKey) {
            values[space.layoutKey] = space.type
        }
    }

    // MARK: Values

    subscript(text key: String) -> String {
        get { values[key] ?? "" }
        set { set(key, newValue) }
    }

    subscript(isOn key: String) -> Bool {
        get { values[key] == "on" }
        set { set(key, newValue ? "on" : "off") }
    }

    subscript(number key: String) -> Double {
        get { Double(values[key] ?? "") ?? 0 }
        set { set(key, Self.format(newValue)) }
    }

    subscript(wholeNumber key: String) -> Double {
        get { self[number: key] }
        // NOTE: the field takes any number, and an Int that can not hold it would end yabai+. The 0 is first, or NaN stays.
        set { set(key, String(Int(min(max(0, newValue), 10_000).rounded()))) }
    }

    /// What the setting goes back to, or nil if the app did not change it.
    func original(of key: String) -> String? {
        guard file[key] != nil, let original = originals[key] else { return nil }

        // NOTE: a space without a layout of its own has the default one, also when the app has changed that.
        let hasDefault = Self.isOfSpace(key) && file[Self.defaultLayout] != nil && original == originals[Self.defaultLayout]
        return hasDefault ? values[Self.defaultLayout] : original
    }

    private static let defaultLayout = "layout"

    private static func isOfSpace(_ key: String) -> Bool {
        key.hasPrefix("--space ")
    }

    private func rememberLayouts() {
        for space in spaces where file[space.layoutKey] == nil {
            originals[space.layoutKey] = values[space.layoutKey]
        }
    }

    /// What the app is about to change for the first time.
    private func rememberOriginal(of key: String) {
        if key == Self.defaultLayout { rememberLayouts() }

        // NOTE: this space has what the app chose as the default layout, so what it had before that counts.
        let hasDefault = Self.isOfSpace(key) && file[Self.defaultLayout] != nil && values[key] == values[Self.defaultLayout]
        originals[key] = hasDefault ? originals[key] ?? originals[Self.defaultLayout] : values[key]
    }

    // MARK: Changes

    func set(_ key: String, _ value: String) {
        guard values[key] != value else { return }
        if file[key] == nil { rememberOriginal(of: key) }

        values[key] = value
        file[key] = value
        save()
        enqueue(key, value)
    }

    func reset(_ key: String) {
        guard file[key] != nil else { return }

        let original = original(of: key)
        file[key] = nil
        save()
        if let original {
            values[key] = original
            enqueue(key, original)
        }
    }

    func resetAll() {
        // NOTE: the default layout is the first, as spaces go back to it.
        reset(Self.defaultLayout)
        file.entries.map(\.key).forEach(reset)
    }

    func selectNextLayout() async {
        await loadSpaces()
        guard let space = spaces.first(where: \.hasFocus), let layout = Layout(rawValue: space.type), let index = Layout.allCases.firstIndex(of: layout) else { return }
        set(space.layoutKey, Layout.allCases[(index + 1) % Layout.allCases.count].rawValue)
    }

    private func enqueue(_ key: String, _ value: String) {
        waiting[key] = value
        guard sending.insert(key).inserted else { return }

        Task {
            while let value = waiting.removeValue(forKey: key) {
                await send(key, value)
            }
            sending.remove(key)

            // NOTE: the layout of all spaces changes with the default one.
            if key.hasSuffix("layout") { await loadSpaces() }
        }
    }

    private func send(_ key: String, _ value: String) async {
        do {
            try await Daemon.shared.send(Self.arguments(key) + [value])
        } catch let error as Daemon.Failure {
            failure = error.message
            let current = await read(key)
            values[key] = current
            if file[key] != nil {
                file[key] = current == original(of: key) ? nil : current
                save()
            }
        } catch {
            failure = error.localizedDescription
        }
    }

    private func read(_ key: String) async -> String? {
        let text = try? await Daemon.shared.send(Self.arguments(key))
        // NOTE: the only value that is printed in another way than it is written.
        return key == "focus_follows_mouse" && text == "disabled" ? "off" : text
    }

    private func save() {
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    /// Writes what was changed last, if that still waits. Nothing else, as the file can also have been changed by hand.
    func saveNow() {
        guard let saving else { return }
        saving.cancel()
        self.saving = nil
        do {
            try file.save()
        } catch {
            failure = error.localizedDescription
        }
    }

    private static func arguments(_ key: String) -> [String] {
        ["config"] + key.split(separator: " ").map(String.init)
    }

    private static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}
