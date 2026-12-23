import SwiftUI

struct SettingsView: View {
    @Bindable var model: SettingsModel
    @State private var section: SettingsSection? = .tiling
    @State private var search = ""

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $section) { section in
                Label(section.title, systemImage: section.symbol).tag(section)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
        } detail: {
            if search.isEmpty {
                SettingsForm(model: model, section: section ?? .tiling)
            } else {
                SearchResults(model: model, search: search)
            }
        }
        .searchable(text: $search, placement: .sidebar, prompt: Text(verbatim: localized("Search settings", "Поиск настроек")))
        .onChange(of: section) { search = "" }
        .alert(localized("The setting was not changed", "Настройка не изменилась"), isPresented: $model.hasFailure) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: model.failure ?? "")
        }
        .frame(minWidth: 720, minHeight: 420)
    }
}
