extension SettingsModel {
    /// Room for another menu bar, which is written as `main:32:0`.
    subscript(barMode key: String) -> String {
        get { bar(key).mode }
        set { self[text: key] = "\(newValue):\(bar(key).top):\(bar(key).bottom)" }
    }

    subscript(barTop key: String) -> Int {
        get { bar(key).top }
        set { self[text: key] = "\(bar(key).mode):\(max(newValue, 0)):\(bar(key).bottom)" }
    }

    subscript(barBottom key: String) -> Int {
        get { bar(key).bottom }
        set { self[text: key] = "\(bar(key).mode):\(bar(key).top):\(max(newValue, 0))" }
    }

    private func bar(_ key: String) -> (mode: String, top: Int, bottom: Int) {
        let parts = self[text: key].split(separator: ":")
        guard parts.count == 3 else { return ("off", 0, 0) }
        return (String(parts[0]), Int(parts[1]) ?? 0, Int(parts[2]) ?? 0)
    }
}
