import SwiftUI

struct MemoryBar: View {
    enum Destination: String, CaseIterable {
        case map = "足迹", timeline = "时光", favorites = "珍藏"

        var symbol: String {
            switch self {
            case .map: "map"
            case .timeline: "photo.stack"
            case .favorites: "star"
            }
        }
    }

    let selection: Destination
    let select: (Destination) -> Void
    let add: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight
    @State private var pressed: Destination?

    private var illuminated: Destination { pressed ?? selection }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Destination.allCases, id: \.self) { item in
                control(item)
            }
            Rectangle().fill(Palette.ink.opacity(0.12)).frame(width: 1, height: 29)
                .padding(.horizontal, 8)
            shutter
        }
        .padding(.leading, 6).padding(.trailing, 8)
        .frame(maxWidth: 460).frame(height: 66)
        .background {
            let body = RoundedRectangle(cornerRadius: 22, style: .continuous)
            body.fill(Palette.card)
                .overlay { body.strokeBorder(Palette.ink.opacity(0.06), lineWidth: 1) }
                .shadow(color: .black.opacity(0.09), radius: 10, y: 4)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: illuminated)
    }

    private func control(_ item: Destination) -> some View {
        let active = item == illuminated
        return Button { select(item) } label: {
            VStack(spacing: 4) {
                Image(systemName: item.symbol)
                    .symbolVariant(active ? .fill : .none)
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 22)
                Text(item.rawValue).font(.caption2.weight(.semibold))
                    .tracking(1.5).lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(active ? Palette.accent : .secondary)
            .frame(maxWidth: .infinity).frame(height: 66)
            .background {
                if active {
                    ZStack(alignment: .top) {
                        LinearGradient(colors: [Palette.accent.opacity(0.19), .clear],
                                       startPoint: .top, endPoint: .bottom)
                            .mask(LinearGradient(colors: [.clear, .black, .clear],
                                                 startPoint: .leading, endPoint: .trailing))
                        Capsule().fill(Palette.accent).frame(width: 30, height: 3)
                            .shadow(color: Palette.accent, radius: 5)
                    }
                    .matchedGeometryEffect(id: "light", in: highlight)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback { down in
            if down { pressed = item }
            else if pressed == item { pressed = nil }
        })
        .accessibilityAddTraits(selection == item ? .isSelected : [])
    }

    private var shutter: some View {
        Button(action: add) {
            ZStack {
                Circle().fill(Palette.accent.opacity(0.12))
                Circle().fill(Palette.action).padding(4)
                Image(systemName: "plus").font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
            }.frame(width: 52, height: 52).contentShape(Circle())
        }
        .buttonStyle(PressFeedback())
        .accessibilityLabel("新建回忆")
    }
}

private struct PressFeedback: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var changed: (Bool) -> Void = { _ in }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.91 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, down in changed(down) }
    }
}
