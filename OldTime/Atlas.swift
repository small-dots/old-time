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
    @AppStorage("atlasTheme") private var theme = AtlasTheme.indigo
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
    @State private var tour: MemoryTour?
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.28)))
    private var swipe: CGFloat = 0
    @State private var forward = true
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
        if let selected, let replacement = journal.replacementIDs[selected] {
            self.selected = replacement
        }
        if let tour, reset || tour.current != selected || !Set(tour.stops).isSubset(of: Set(items.map(\.id))) {
            self.tour = nil
        }
        if current == nil || reset {
            selected = journal.demo && year == nil && items.contains(where: { $0.id == "west" }) ? "west" : items.first?.id
            focus = false
            camera = UUID()
        }
        revision = journal.revision
    }

    private func choose(_ visit: Visit) {
        tour = nil
        center(visit)
    }

    private func center(_ visit: Visit) {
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
        if var route = tour {
            guard route.stops.indices.contains(route.index + offset) else { return }
            route.move(to: route.index + offset)
            show(route, forward: offset > 0)
            return
        }
        guard let idx = items.firstIndex(where: { $0.id == selected }), items.count > 1 else { return }
        forward = offset > 0
        choose(items[(idx + offset + items.count) % items.count])
    }

    private func show(_ route: MemoryTour, forward: Bool = true) {
        guard let visit = items.first(where: { $0.id == route.current }) else { tour = nil; return }
        self.forward = forward
        tour = route
        center(visit)
    }

    private func toggleTour() {
        guard var route = tour else { return }
        if route.running {
            route.pause()
            tour = route
        } else {
            route.resume()
            show(route)
        }
    }

    private func playTour() async {
        guard var route = tour, route.running else { return }
        do {
            try await Task.sleep(for: .seconds(MemoryTour.duration * (1 - route.progress(at: Date()))))
        } catch { return }
        guard !Task.isCancelled, route == tour, scenePhase == .active, panel == nil else { return }
        route.advance()
        if route.finished { tour = route }
        else { show(route) }
    }

    var body: some View {
        GeometryReader { geo in
            let height = min(318, geo.size.height * 0.44)
            let dockHeight = traveling ? min(284, geo.size.height * 0.46) : min(height, max(114, (compact ? 114 : height) - drag))
            ZStack(alignment: .bottom) {
                FootprintMap(theme: theme, visits: items, version: revision, year: year, cumulative: cumulative, selected: selected,
                             camera: camera, focus: focus, topInset: geo.safeAreaInsets.top, choose: choose,
                             group: { panel = .list("这里的回忆", $0) })
                    .padding(.bottom, dockHeight - 10)
                    .ignoresSafeArea(edges: .top)
                Group {
                    if traveling {
                        playbackDock
                    } else {
                        standardDock(height: dockHeight)
                    }
                }
                .padding(.horizontal, 19).padding(.bottom, 7)
                .frame(height: dockHeight)
                .background(Palette.paper, in: UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14))
                .background(alignment: .bottom) {
                    Rectangle().fill(Palette.paper).frame(height: 15).ignoresSafeArea(edges: .bottom)
                }
            }
        }
        .overlay(alignment: .top) {
            mapTools.environment(\.colorScheme, theme == .mist ? .light : .dark)
        }
        .background(Palette.paper.ignoresSafeArea())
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
        .task(id: tour) { await playTour() }
        .onChange(of: panel?.id) { if panel != nil { playing = false; tour?.pause() } }
        .onChange(of: scenePhase) { if scenePhase != .active { playing = false; tour?.pause() } }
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
                            Button("关闭", systemImage: "xmark") { panel = nil }.labelStyle(.iconOnly)
                        }
                    }
                }
            }.presentationDragIndicator(.visible)
        }
        .overlay {
            if journal.busy, !journal.visits.isEmpty {
                ScanProgress().padding(20).frame(maxWidth: 290).background(Palette.paper, in: .rect(cornerRadius: 10))
            }
        }
    }

    private func locate(_ item: Visit) {
        panel = nil
        choose(item)
    }

    private func standardDock(height: CGFloat) -> some View {
        VStack(spacing: 8) {
            Capsule().fill(Palette.ink.opacity(0.22)).frame(width: 32, height: 4)
                .frame(maxWidth: .infinity).frame(height: 24)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(motion) { tour = nil; compact.toggle() } }
                .accessibilityLabel("展开或收起回忆卡片").accessibilityAddTraits(.isButton)
            if height > 170 {
                preview.frame(maxHeight: .infinity).clipped()
            } else {
                Spacer(minLength: 0)
            }
            if let tour {
                TourControls(tour: tour, step: step, toggle: toggleTour) {
                    withAnimation(motion) { self.tour = nil }
                }
            } else {
                MemoryBar(selection: barSelection) { destination in
                    switch destination {
                    case .map: focus = false; camera = UUID()
                    case .timeline: panel = .list("时光", journal.visits)
                    case .favorites: panel = .list("珍藏", journal.visits.filter(\.favorite))
                    }
                } add: {
                    panel = .add
                }
            }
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
            tour = nil
            year = active ? (year ?? years.first) : nil
            if !active { cumulative = false }
            refresh(reset: true)
        }
    }

    private var playbackDock: some View {
        let index = years.firstIndex(of: year ?? 0) ?? 0
        return VStack(spacing: 8) {
            HStack {
                Text(String(year ?? 0)).font(.system(.largeTitle, design: .serif).bold())
                    .contentTransition(.numericText())
                Spacer()
                Picker("范围", selection: $cumulative) {
                    Text("单年").tag(false)
                    Text("累计").tag(true)
                }.pickerStyle(.segmented).frame(maxWidth: 138)
                    .onChange(of: cumulative) { playing = false; refresh(reset: true) }
                Button { travel(false) } label: {
                    Image(systemName: "xmark").font(.body.weight(.medium)).foregroundStyle(Palette.ink)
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
                        StoryDisclosure()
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
            .updating($swipe) { value, state, _ in
                let delta = value.translation
                guard !reduce, !compact, items.count > 1, abs(delta.width) > abs(delta.height) else { return }
                state = max(-90, min(90, delta.width * 0.55))
            }
            .updating($drag) { value, state, _ in
                if abs(value.translation.height) > abs(value.translation.width) { state = value.translation.height }
            }
            .onEnded { value in
                let dy = value.translation.height, dx = value.translation.width
                if abs(dx) > abs(dy) {
                    if !compact, abs(dx) > 40 || (abs(dx) > 20 && abs(value.predictedEndTranslation.width) > 110) {
                        step(dx < 0 ? 1 : -1)
                    }
                } else if dy < -55 && !compact, let current {
                    panel = .detail(current)
                } else if abs(dy) > 28 {
                    withAnimation(motion) { tour = nil; compact = dy > 0 }
                }
            }
    }

    private var mapTools: some View {
        AtlasHeader(theme: $theme, demo: journal.demo, hasAnniversary: !anniversaries.isEmpty,
                    year: year, years: years, exitDemo: {
            playing = false
            journal.ready = false
            journal.demo = false
            journal.visits = []
        }, anniversary: { panel = .list("那年今日", anniversaries) },
           search: { panel = .search }, statistics: { panel = .stats },
           travel: { travel(true) }, filter: { key in
            guard let key else { travel(false); return }
            playing = false
            year = key
            refresh(reset: true)
        })
    }

    @ViewBuilder private var preview: some View {
        if let current, let cover = current.photos.first {
            MemoryCard(visit: current, cover: cover, touring: tour != nil, canTour: items.count > 1,
                       open: { panel = .detail(current) }) {
                guard let route = MemoryTour(visits: items, startingAt: current.id) else { return }
                withAnimation(motion) { show(route) }
            }
            .contextMenu {
                Button(current.favorite ? "取消珍藏" : "珍藏", systemImage: current.favorite ? "star.slash" : "star") {
                    Task { await journal.toggleFavorite(current) }
                }.disabled(journal.busy)
                Button("查看故事", systemImage: "book") { panel = .detail(current) }
            }
            .offset(x: swipe)
            .opacity(1 - abs(swipe) / 500)
            .id(current.id)
            .transition(reduce ? .opacity : .push(from: forward ? .trailing : .leading))
            .accessibilityAction(named: "上一段回忆") { step(-1) }
            .accessibilityAction(named: "下一段回忆") { step(1) }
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

    private var barSelection: MemoryBar.Destination {
        switch panel {
        case .list("时光", _): .timeline
        case .list("珍藏", _): .favorites
        default: .map
        }
    }
}

private struct StoryDisclosure: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Palette.accent).frame(width: 30, height: 30)
            .background(Palette.accent.opacity(0.09), in: Circle()).accessibilityHidden(true)
    }
}
