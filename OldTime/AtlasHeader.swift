import SwiftUI

struct AtlasHeader: View {
    @Binding var theme: AtlasTheme
    let demo: Bool
    let hasAnniversary: Bool
    let year: Int?
    let years: [Int]
    let exitDemo: () -> Void
    let anniversary: () -> Void
    let search: () -> Void
    let statistics: () -> Void
    let travel: () -> Void
    let filter: (Int?) -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                tool("搜索回忆", "magnifyingglass", action: search)
                if demo {
                    separator
                    Button(action: exitDemo) {
                        ViewThatFits(in: .horizontal) {
                            Text("退出示例").fixedSize()
                            Text("退出").fixedSize()
                            Image(systemName: "xmark")
                        }.font(.system(size: 14, weight: .medium))
                            .padding(.horizontal, 10).frame(height: 44).contentShape(Rectangle())
                    }
                } else if hasAnniversary {
                    separator
                    tool("那年今日", "calendar.badge.clock", action: anniversary)
                }
            }
            .padding(2)
            .background { glass }

            Spacer(minLength: 0)

            HStack(spacing: 0) {
                Menu {
                    Picker("地图主题", selection: $theme) {
                        ForEach(AtlasTheme.allCases, id: \.self) { option in
                            Label(option.title, systemImage: option.symbol).tag(option)
                        }
                    }.pickerStyle(.inline)
                } label: {
                    Image(systemName: "square.3.layers.3d")
                        .font(.system(size: 19, weight: .medium))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .menuIndicator(.hidden)
                .accessibilityLabel("地图主题").accessibilityValue(theme.title)
                separator
                tool("足迹统计", "chart.bar.xaxis", action: statistics)
                separator
                Menu {
                    Button(action: travel) {
                        Label("时间旅行", systemImage: "play.circle")
                    }.disabled(years.isEmpty)
                    Divider()
                    Picker("年份", selection: Binding(get: { year }, set: filter)) {
                        Text("所有年份").tag(nil as Int?)
                        ForEach(years.reversed(), id: \.self) { value in
                            Text("\(String(value)) 年").tag(Optional(value))
                        }
                    }.pickerStyle(.inline)
                } label: {
                    yearLabel
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("年份筛选与时间旅行")
                .accessibilityValue(year.map(String.init) ?? "所有年份")
            }
            .padding(2)
            .background { glass }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .padding(.horizontal, 14).padding(.top, 8)
    }

    private var separator: some View {
        Rectangle().fill(.primary.opacity(0.18)).frame(width: 1, height: 18)
    }

    @ViewBuilder private var glass: some View {
        if reduceTransparency {
            Capsule().fill(Palette.card).shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        } else if #available(iOS 26.0, macCatalyst 26.0, *) {
            Capsule().fill(.clear).glassEffect(.regular, in: .capsule)
        } else {
            Capsule().fill(.regularMaterial)
                .overlay { Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.75) }
                .shadow(color: .black.opacity(0.13), radius: 6, y: 2)
        }
    }

    private var yearLabel: some View {
        HStack(spacing: 5) {
            Image(systemName: "calendar").font(.system(size: 16, weight: .medium))
            Text(year.map(String.init) ?? "年份")
                .font(.system(size: 15, weight: .semibold)).monospacedDigit()
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(year == nil ? Color.primary : Palette.accent)
        .padding(.leading, 10).padding(.trailing, 12)
        .frame(height: 44).contentShape(Rectangle())
    }

    private func tool(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel(title).help(title)
    }
}
