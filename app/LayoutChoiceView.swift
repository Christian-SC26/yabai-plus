import SwiftUI

struct LayoutChoiceView: View {
    @Bindable var choice: LayoutChoice
    let showExample: () -> Void
    let use: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text(verbatim: localized("How should yabai+ arrange your windows?", "Как yabai+ расставлять ваши окна?"))
                    .font(.title)
                    .bold()
                Text(verbatim: localized("You can change this at any time in the menu bar, for each space on its own.", "Это можно изменить в любой момент в строке меню, для каждого пространства отдельно."))
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 16) {
                ForEach(LayoutChoice.layouts) { layout in
                    LayoutCard(layout: layout, isSelected: choice.selected == layout) { choice.selected = layout }
                }
            }
            Toggle(isOn: $choice.usesKeys) {
                Text(verbatim: localized("Go between windows with ⌃⌥ and the arrow keys, and move them with ⌘ as well", "Переходить между окнами клавишами ⌃⌥ и стрелками, а с ⌘ двигать окна"))
            }
            .toggleStyle(.checkbox)
            HStack {
                Button(localized("Show an Example of Scroll", "Показать ленту на примере"), action: showExample)
                Spacer()
                Button(localized("Continue", "Продолжить"), action: use)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .multilineTextAlignment(.center)
        .padding(32)
        .frame(width: 780)
    }
}
