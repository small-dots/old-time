import SwiftUI

struct MemoryBar: View {
    enum Destination: String, CaseIterable {
        case map = "足迹", timeline = "时光", favorites = "珍藏"

        @ViewBuilder func glyph(active: Bool) -> some View {
            if self == .map {
                TrailPrint().fill(style: FillStyle(eoFill: true))
                    .frame(width: 24, height: 24)
            } else {
                Image(systemName: self == .timeline ? "photo.stack" : "star")
                    .symbolVariant(active ? .fill : .none)
                    .font(.system(size: 20, weight: .medium))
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
                item.glyph(active: active).frame(height: 22)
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

// A winding trail cut through the sole, optically sized for the tab bar.
private struct TrailPrint: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 6, y: 23))
        p.addCurve(to: CGPoint(x: 6, y: 14), control1: CGPoint(x: 1, y: 22), control2: CGPoint(x: 7, y: 18))
        p.addCurve(to: CGPoint(x: 5, y: 8), control1: CGPoint(x: 5, y: 12), control2: CGPoint(x: 3, y: 11))
        p.addCurve(to: CGPoint(x: 19, y: 9), control1: CGPoint(x: 8, y: 4), control2: CGPoint(x: 18, y: 5))
        p.addCurve(to: CGPoint(x: 13, y: 19), control1: CGPoint(x: 20, y: 13), control2: CGPoint(x: 14, y: 15))
        p.addCurve(to: CGPoint(x: 6, y: 23), control1: CGPoint(x: 12, y: 22), control2: CGPoint(x: 10, y: 24))
        p.closeSubpath()
        for (x, y, r): (CGFloat, CGFloat, CGFloat) in [(6.4, 2.9, 2.25), (11.3, 2.2, 1.83),
                                                      (15.4, 2.9, 1.55), (18.8, 4.45, 1.34), (21, 7, 1.1)] {
            p.addEllipse(in: CGRect(x: x-r, y: y-r, width: r*2, height: r*2.1))
        }
        p.move(to: CGPoint(x: 16, y: 8))
        p.addCurve(to: CGPoint(x: 11.8, y: 14), control1: CGPoint(x: 15, y: 11), control2: CGPoint(x: 6, y: 10))
        p.addCurve(to: CGPoint(x: 6, y: 21), control1: CGPoint(x: 15, y: 17), control2: CGPoint(x: 7, y: 18))
        p.addCurve(to: CGPoint(x: 9.4, y: 14), control1: CGPoint(x: 6.5, y: 18), control2: CGPoint(x: 12, y: 17))
        p.addCurve(to: CGPoint(x: 16, y: 8), control1: CGPoint(x: 5, y: 9), control2: CGPoint(x: 14, y: 10))
        p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}
