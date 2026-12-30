import SwiftUI

struct TourControls: View {
    let tour: MemoryTour
    let step: (Int) -> Void
    let toggle: () -> Void
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(spacing: 4) {
            TimelineView(.animation(minimumInterval: reduce ? 1 : 1 / 24, paused: !tour.running)) { time in
                HStack(spacing: 4) {
                    ForEach(tour.stops.indices, id: \.self) { n in
                        Capsule().fill(Palette.accent.opacity(0.15))
                            .overlay(alignment: .leading) {
                                let progress = n == tour.index ? tour.progress(at: time.date) : (n < tour.index ? 1.0 : 0)
                                GeometryReader { geo in
                                    Capsule().fill(Palette.accent).frame(width: geo.size.width * progress)
                                }
                            }
                    }
                }
            }.frame(height: 3).accessibilityHidden(true)
            ZStack {
                HStack {
                    Text("\(tour.index + 1) / \(tour.stops.count)")
                        .font(.caption.monospacedDigit().weight(.medium)).foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                        .accessibilityLabel("漫游第 \(tour.index + 1) 站，共 \(tour.stops.count) 站")
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel("结束漫游")
                }
                HStack(spacing: 8) {
                    transport("backward.end.fill", "上一站") { step(-1) }.disabled(tour.index == 0)
                    Button(action: toggle) {
                        Image(systemName: tour.finished ? "arrow.counterclockwise.circle.fill" :
                                (tour.running ? "pause.circle.fill" : "play.circle.fill"))
                            .font(.system(size: 42)).foregroundStyle(Palette.accent)
                            .frame(width: 48, height: 48)
                            .contentTransition(.symbolEffect(.replace))
                    }.accessibilityLabel(tour.finished ? "重新播放" : (tour.running ? "暂停漫游" : "继续漫游"))
                    transport("forward.end.fill", "下一站") { step(1) }
                        .disabled(tour.index == tour.stops.count - 1)
                }
            }
        }
        .frame(height: 66).buttonStyle(.plain)
    }

    private func transport(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.medium))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel(label)
    }
}
