struct SettingGroup: Identifiable {
    let title: String
    let settings: [Setting]

    var id: String { settings.first?.key ?? title }
}
