import SwiftUI

struct SettingsView: View {
    @Bindable var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $model.section) { section in
                Label(section.title, systemImage: section.symbol).tag(section)
            }
            // NOTE: not on the split view, where a click on the field gives focus to the first field of the form.
            .searchable(text: $model.search, placement: .sidebar, prompt: Text(verbatim: localized("Search settings", "Поиск настроек")))
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
        } detail: {
            if model.search.isEmpty {
                SettingsForm(model: model, section: model.section ?? model.lastSection)
            } else {
                SearchResults(model: model, search: model.search)
            }
        }
        .alert(localized("The setting was not changed", "Настройка не изменилась"), isPresented: $model.hasFailure) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: model.failure ?? "")
        }
        .frame(minWidth: 720, minHeight: 420)
    }
}
