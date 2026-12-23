import SwiftUI

struct LayoutCard: View {
    let layout: Layout
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 8) {
                LayoutPicture(layout: layout)
                    .padding(6)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(.tint, lineWidth: 3)
                            .opacity(isSelected ? 1 : 0)
                    }
                Text(verbatim: layout == .float ? localized("Leave them alone", "Не трогать") : layout.title)
                    .font(.headline)
                Text(verbatim: help)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var help: String {
        switch layout {
        case .bsp:       localized("All windows fit on the display", "Все окна умещаются на экране")
        case .stack:     localized("One on top of the other", "Одно поверх другого")
        case .scroll:    localized("A row that goes on past the edges", "Ряд продолжается за краями экрана")
        case .accordion: localized("One is large, the others show a strip", "Одно раскрыто, от остальных полоски")
        case .float:     localized("Arrange windows yourself for now", "Пока расставлять окна самому")
        }
    }
}
