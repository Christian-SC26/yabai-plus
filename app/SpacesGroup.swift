import SwiftUI

struct SpacesGroup: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section {
            ForEach(model.spaces) { space in
                LabeledContent {
                    HStack {
                        ResetButton(model: model, key: space.layoutKey)
                        Picker(selection: $model[text: space.layoutKey]) {
                            ForEach(Layout.allCases) { layout in
                                Label(layout.title, systemImage: layout.symbol).tag(layout.rawValue)
                            }
                        } label: {
                            Text(verbatim: space.name)
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                } label: {
                    Text(verbatim: space.name)
                    if hasDisplays {
                        Text(verbatim: localized("Display \(space.display)", "Дисплей \(space.display)"))
                    }
                }
            }
        } header: {
            Text(verbatim: localized("Layouts", "Раскладки"))
        }
    }

    private var hasDisplays: Bool {
        Set(model.spaces.map(\.display)).count > 1
    }
}
