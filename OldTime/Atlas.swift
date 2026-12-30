import SwiftUI

enum Panel: Identifiable {
    case list(String, [Visit])
    case stats, add, search, detail(Visit)
    var id: String {
        switch self {
        case .list(let name, _): name
        case .stats: "stats"
        case .add: "add"
        case .search: "search"
        case .detail(let visit): visit.id
        }
    }
}

struct Atlas: View {
    @Environment(Journal.self) var journal
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var panel: Panel?
    @State private var selected: String?
    @State private var year: Int?
    @State private var focus = false
    @State private var camera = UUID()
    @State private var compact = false
    @GestureState private var drag: CGFloat = 0
    @State private var items = [Visit]()
    @State private var years = [Int]()
    @State private var revision = UUID()
    @State private var traveling = false
    @State private var cumulative = false
    @State private var playing = false
    @State private var anniversaries = [Visit]()
    @Environment(\.scenePhase) private var scenePhase

    private var current: Visit? { items.first { $0.id == selected } }
    private var motion: Animation? { reduce ? nil : .snappy(duration: 0.35) }

    private func refresh(reset: Bool) {
        if revision != journal.revision {
            years = Set(journal.visits.filter { $0.point != nil }.compactMap(\.year)).sorted()
            anniversaries = Timeline.anniversaries(journal.visits)
        }
        if let year, !years.contains(year) { self.year = nil }
        if years.isEmpty { traveling = false; playing = false }
        if traveling && year == nil { year = years.first }
        items = Timeline.mapped(journal.visits, through: year, cumulative: cumulative)
        if current == nil || reset {
            selected = journal.demo && year == nil ? "west" : items.first?.id
            focus = false
            camera = UUID()
        }
        revision = journal.revision
    }

    private func choose(_ visit: Visit) {
        playing = false
        if !items.contains(where: { $0.id == visit.id }) {
            traveling = false
            year = nil
            refresh(reset: false)
        }
        withAnimation(motion) {
            selected = visit.id
            compact = false
        }
        focus = true
        camera = UUID()
    }

    private func step(_ offset: Int) {
        guard let idx = items.firstIndex(where: { $0.id == selected }), items.count > 1 else { return }
        choose(items[(idx + offset + items.count) % items.count])
    }

    var body: some View {
        GeometryReader { geo in
            let height = min(300, geo.size.height * 0.415)
            let dockHeight = traveling ? min(284, geo.size.height * 0.46) : min(height, max(102, (compact ? 102 : height) - drag))
            ZStack(alignment: .bottom) {
                FootprintMap(visits: items, version: revision, year: year, cumulative: cumulative, selected: selected,
                             camera: camera, focus: focus, choose: choose,
                             group: { panel = .list("这里的回忆", $0) })
                    .padding(.bottom, dockHeight - 17)
                    .ignoresSafeArea(edges: .top)
                    .overlay(alignment: .top) { mapTools.padding(.horizontal, 18).padding(.top, 9) }
                Group {
                    if traveling {
                        playbackDock
                    } else {
                        standardDock(height: dockHeight)
                    }
                }
                .padding(.horizontal, 19).padding(.bottom, 7)
                .frame(height: dockHeight)
                .background(.regularMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 29, topTrailingRadius: 29))
                .background(alignment: .bottom) {
                    Rectangle().fill(.background).frame(height: 15).ignoresSafeArea(edges: .bottom)
                }
            }
        }
        .task { refresh(reset: true) }
        .task(id: playing) {
            guard playing else { return }
            while playing && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2.6)) } catch { return }
                guard playing, !Task.isCancelled, let year, let i = years.firstIndex(of: year),
                      i + 1 < years.count else { playing = false; break }
                seek(i + 1)
                if i + 2 == years.count { playing = false }
            }
        }
        .onChange(of: panel?.id) { if panel != nil { playing = false } }
        .onChange(of: scenePhase) { if scenePhase != .active { playing = false } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            anniversaries = Timeline.anniversaries(journal.visits)
        }
        .onChange(of: journal.revision) { refresh(reset: false) }
        .sensoryFeedback(.selection, trigger: selected)
        .sheet(item: $panel) { route in
            NavigationStack {
                Group {
                    switch route {
                    case .list(let title, let list):
                        VisitList(title: title, entries: list)
                    case .search: VisitList(title: "搜索回忆", entries: journal.visits, search: true)
                    case .stats: Statistics()
                    case .detail(let item): StoryDetail(initial: item, locate: locate)
                    case .add: Editor(original: nil) { visit in
                        refresh(reset: false)
                        if visit.point != nil { choose(visit) }
                    }
                    }
                }
                .navigationDestination(for: Visit.self) { StoryDetail(initial: $0, locate: locate) }
                .toolbar {
                    if route.id != "add" {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { panel = nil }
                        }
                    }
                }
            }.presentationDragIndicator(.visible)
        }
        .overlay {
            if journal.busy, !journal.visits.isEmpty {
                ScanProgress().padding(20).frame(maxWidth: 290).background(.regularMaterial, in: .rect(cornerRadius: 22))
            }
        }
    }

    private func locate(_ item: Visit) {
        panel = nil
        choose(item)
    }

    private func standardDock(height: CGFloat) -> some View {
        VStack(spacing: 8) {
            Capsule().fill(.tertiary).frame(width: 38, height: 5)
                .frame(maxWidth: .infinity).frame(height: 24)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(motion) { compact.toggle() } }
                .accessibilityLabel("展开或收起回忆卡片").accessibilityAddTraits(.isButton)
            if height > 140 { preview.frame(maxHeight: .infinity).clipped() }
            Spacer(minLength: 0)
            tabs
        }.simultaneousGesture(slide)
    }

    private func seek(_ index: Int) {
        guard years.indices.contains(index) else { return }
        year = years[index]
        refresh(reset: true)
    }

    private func travel(_ active: Bool) {
        playing = false
        withAnimation(motion) {
            traveling = active
            compact = false
            year = active ? (year ?? years.first) : nil
            if !active { cumulative = false }
            refresh(reset: true)
        }
    }

    private var playbackDock: some View {
        let index = years.firstIndex(of: year ?? 0) ?? 0
        return VStack(spacing: 8) {
            HStack {
                Text(String(year ?? 0)).font(.system(.largeTitle, design: .rounded).bold())
                    .contentTransition(.numericText())
                Spacer()
                Picker("范围", selection: $cumulative) {
                    Text("单年").tag(false)
                    Text("累计").tag(true)
                }.pickerStyle(.segmented).frame(maxWidth: 138)
                    .onChange(of: cumulative) { playing = false; refresh(reset: true) }
                Button { travel(false) } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                }.accessibilityLabel("退出时间旅行")
            }
            if let current, let photo = current.photos.first {
                Button { panel = .detail(current) } label: {
                    HStack(spacing: 12) {
                        Picture(photo: photo, pixels: 360).frame(width: 94, height: 64)
                            .clipShape(.rect(cornerRadius: 13))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(current.heading).font(.headline).lineLimit(1)
                            Text("\(items.count) 段回忆 · \(items.reduce(0) { $0 + $1.photos.count }) 张照片")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain)
            }
            Slider(value: Binding(get: { Double(index) }, set: {
                playing = false
                seek(Int($0.rounded()))
            }), in: 0...Double(max(1, years.count - 1)), step: 1)
            .disabled(years.count < 2).accessibilityLabel("回忆年份").accessibilityValue(String(year ?? 0))
            HStack {
                Text(String(years.first ?? 0))
                Spacer()
                Button { playing = false; seek(index - 1) } label: {
                    Image(systemName: "backward.end.fill").frame(width: 44, height: 44)
                }.disabled(index == 0).accessibilityLabel("上一年")
                Button {
                    if !playing && index == years.count - 1 { seek(0) }
                    playing.toggle()
                } label: {
                    Image(systemName: playing ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 44)).contentTransition(.symbolEffect(.replace))
                }.disabled(years.count < 2).accessibilityLabel(playing ? "暂停" : "播放")
                Button { playing = false; seek(index + 1) } label: {
                    Image(systemName: "forward.end.fill").frame(width: 44, height: 44)
                }.disabled(index >= years.count - 1).accessibilityLabel("下一年")
                Spacer()
                Text(String(years.last ?? 0))
            }.font(.callout.monospacedDigit()).foregroundStyle(.secondary).buttonStyle(.borderless)
        }.padding(.top, 12)
    }

    private var slide: some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($drag) { value, state, _ in
                if abs(value.translation.height) > abs(value.translation.width) { state = value.translation.height }
            }
            .onEnded { value in
                let dy = value.translation.height, dx = value.translation.width
                if abs(dx) > abs(dy) {
                    if abs(dx) > 40 && !compact { step(dx < 0 ? 1 : -1) }
                } else if dy < -55 && !compact, let current {
                    panel = .detail(current)
                } else if abs(dy) > 28 {
                    withAnimation(motion) { compact = dy > 0 }
                }
            }
    }

    private var mapTools: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Button { panel = .search } label: {
                    Label(journal.demo ? "杭州 · 西湖" : "搜索回忆", systemImage: "magnifyingglass")
                        .font(.headline).padding(.horizontal, 16).frame(height: 46)
                }.glass()
                Spacer()
                Button {
                    panel = .stats
                } label: { Image(systemName: "chart.bar.fill").frame(width: 46, height: 46) }
                    .glass().accessibilityLabel("足迹统计")
                Menu {
                    Button { travel(true) } label: {
                        Label("时间旅行", systemImage: "play.circle")
                    }.disabled(years.isEmpty)
                    Button("所有年份") { travel(false) }
                    ForEach(years.reversed(), id: \.self) { key in
                        Button("\(String(key)) 年") { playing = false; year = key; refresh(reset: true) }
                    }
                } label: {
                    if let year { Text(String(year)).padding(.horizontal, 11).frame(height: 46) }
                    else { Image(systemName: "slider.horizontal.3").frame(width: 46, height: 46) }
                }.glass().accessibilityLabel("按年份筛选")
            }
            if !traveling {
                HStack {
                    if journal.demo {
                        Button("退出示例") { journal.ready = false; journal.demo = false; journal.visits = [] }
                            .font(.subheadline.bold()).padding(.horizontal, 12).frame(height: 38).glass()
                    } else if !anniversaries.isEmpty {
                        Button { panel = .list("那年今日", anniversaries) } label: {
                            Label("那年今日", systemImage: "calendar")
                                .font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(height: 38)
                        }.glass()
                    }
                    Spacer()
                    if years.count > 1 {
                        Button { travel(true) } label: {
                            Label("时间旅行", systemImage: "play.circle.fill")
                                .font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(height: 38)
                        }.glass()
                    }
                }
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if let current, let cover = current.photos.first {
            Button { panel = .detail(current) } label: {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(current.heading).font(.title2.bold()).lineLimit(1)
                            Label(current.subtitle, systemImage: "mappin.and.ellipse")
                                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    Picture(photo: cover).clipShape(.rect(cornerRadius: 17))
                }.id(current.id).transition(.opacity)
            }.buttonStyle(.plain).accessibilityHint("左右滑动切换地点，上滑查看故事")
        } else if journal.busy { ScanProgress() }
        else {
            VStack(spacing: 8) {
                Text(journal.visits.isEmpty ? "还没有足迹" : "这些回忆还缺少地点").font(.headline)
                Button(journal.visits.isEmpty ? "相册与导入" : "整理照片") {
                    if journal.visits.isEmpty { panel = .stats }
                    else { panel = .list("待整理", journal.visits.filter { $0.point == nil }) }
                }
            }
        }
    }

    private var tabs: some View {
        HStack(spacing: 16) {
            HStack(spacing: 0) {
                tab("足迹", "map.fill", active: true) { focus = false; camera = UUID() }
                tab("时光", "clock") { panel = .list("时光", journal.visits) }
                tab("珍藏", "heart") { panel = .list("珍藏", journal.visits.filter(\.favorite)) }
            }
            .padding(4).background(.background, in: Capsule()).shadow(color: .black.opacity(0.08), radius: 7)
            Button { panel = .add } label: {
                Image(systemName: "plus").font(.title2.weight(.medium)).foregroundStyle(.white)
                    .frame(width: 59, height: 59).background(.blue, in: Circle())
            }.accessibilityLabel("新建回忆")
        }
    }

    private func tab(_ title: String, _ symbol: String, active: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                Text(title).font(.caption2.weight(.medium))
            }.frame(maxWidth: .infinity).frame(height: 50)
                .foregroundStyle(active ? Color.blue : Color.primary)
                .background(active ? Color.blue.opacity(0.1) : Color.clear, in: Capsule())
        }
    }
}

extension View {
    func glass() -> some View {
        foregroundStyle(.primary)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.12), radius: 7, y: 3)
    }
}
