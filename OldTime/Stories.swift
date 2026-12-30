import SwiftUI

struct VisitList: View {
    @Environment(Journal.self) var journal
    let title: String
    let entries: [Visit]
    var search = false
    @State private var query = ""
    @State private var selecting = false
    @State private var selected = Set<String>()
    @State private var pending: Removal?

    private var list: some View {
        let latest = Dictionary(uniqueKeysWithValues: journal.visits.map { ($0.id, $0) })
        let live = entries.compactMap { latest[$0.id] ?? latest[journal.replacementIDs[$0.id] ?? ""] }.filter {
            (title != "珍藏" || $0.favorite) && (title != "待整理" || $0.point == nil)
        }
        let items = Timeline.filtered(live, year: nil, query: query)
        return List(items) { item in
            Group {
                if selecting {
                    Button {
                        if !selected.insert(item.id).inserted { selected.remove(item.id) }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                .font(.title2).foregroundStyle(Palette.accent)
                            row(item)
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected.contains(item.id) ? .isSelected : [])
                } else {
                    NavigationLink(value: item) { row(item) }
                        .swipeActions(allowsFullSwipe: false) {
                            Button("删除", systemImage: "trash", role: .destructive) {
                                pending = Removal(visits: [item])
                            }.disabled(journal.busy)
                        }
                }
            }
            .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
        }.listStyle(.insetGrouped).journalBackground()
        .overlay {
            if items.isEmpty {
                ContentUnavailableView(title == "珍藏" ? "还没有珍藏" : "没有找到回忆",
                                       systemImage: title == "珍藏" ? "heart" : "photo.on.rectangle")
            }
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(selecting ? "完成" : "选择") {
                    selected.removeAll()
                    selecting.toggle()
                }.disabled(items.isEmpty && !selecting)
            }
            if selecting {
                ToolbarItem(placement: .bottomBar) {
                    Button("删除所选（\(selected.count)）", systemImage: "trash", role: .destructive) {
                        pending = Removal(visits: items.filter { selected.contains($0.id) })
                    }.disabled(selected.isEmpty || journal.busy)
                }
            }
        }
        .onChange(of: query) { selected.removeAll() }
        .onChange(of: journal.revision) { selected.removeAll() }
        .confirmRemoval($pending) { _ in selected.removeAll(); selecting = false }
    }

    private func row(_ item: Visit) -> some View {
        HStack(spacing: 12) {
            if let photo = item.photos.first {
                Picture(photo: photo, pixels: 240).frame(width: 78, height: 84)
                    .clipShape(.rect(cornerRadius: 14))
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(item.heading).font(.headline).lineLimit(2)
                Text(item.subtitle).foregroundStyle(.secondary).font(.caption).lineLimit(2)
                if !item.note.isEmpty { Text(item.note).font(.subheadline).lineLimit(2) }
            }
        }.padding(.vertical, 4)
    }

    var body: some View {
        if search { list.searchable(text: $query, prompt: "地点、年份或故事") }
        else { list }
    }
}

struct StoryDetail: View {
    @Environment(Journal.self) var journal
    let initial: Visit
    let locate: (Visit) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pending: Removal?
    @State private var managing = false
    @State private var deleted = false
    @State private var editing = false
    @State private var enlarged: Int?
    @Namespace private var transition
    var item: Visit {
        let id = journal.replacementIDs[initial.id] ?? initial.id
        return journal.visits.first { $0.id == id } ?? initial
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let cover = item.photos.first {
                    thumbnail(cover, index: 0).frame(height: 280)
                }
                Text(item.heading).font(.system(.title, design: .serif).weight(.semibold)).foregroundStyle(Palette.ink)
                Button {
                    if item.point != nil { locate(item) } else { editing = true }
                } label: {
                    Label(item.subtitle, systemImage: item.point == nil ? "mappin.and.ellipse" : "map")
                        .font(.subheadline).frame(minHeight: 44)
                }.accessibilityHint(item.point == nil ? "编辑地点" : "在地图上查看")
                if !item.note.isEmpty {
                    Text(item.note).lineSpacing(7).textSelection(.enabled)
                } else {
                    Button("写下那天的故事", systemImage: "square.and.pencil") { editing = true }
                        .frame(minHeight: 44)
                }
                if item.photos.count > 1 {
                    HStack {
                        Text("\(item.photos.count) 张照片").font(.headline)
                        Spacer()
                        Button("选择照片移除") { managing = true }.frame(minHeight: 44)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(1..<item.photos.count, id: \.self) { i in
                            thumbnail(item.photos[i], index: i).aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle(item.place).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    var update = item
                    update.favorite.toggle()
                    Task { await journal.save(update) }
                } label: {
                    Image(systemName: item.favorite ? "heart.fill" : "heart")
                        .foregroundStyle(Palette.accent)
                }.disabled(journal.busy).accessibilityLabel(item.favorite ? "取消珍藏" : "珍藏")
                Menu {
                    Button("编辑回忆", systemImage: "square.and.pencil") { editing = true }
                    if item.photos.count > 1 {
                        Button("选择照片移除", systemImage: "checkmark.circle") { managing = true }
                    }
                    Divider()
                    Button("删除整段回忆", systemImage: "trash", role: .destructive) {
                        pending = Removal(visits: [item])
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .disabled(journal.busy).accessibilityLabel("更多操作")
            }
        }
        .sensoryFeedback(.selection, trigger: item.favorite)
        .confirmRemoval($pending) { _ in dismiss() }
        .sheet(isPresented: $managing, onDismiss: { if deleted { dismiss() } }) {
            PhotoSelection(visit: item) { deleted = $0.remainder == nil }
        }
        .sheet(isPresented: $editing) { NavigationStack { Editor(original: item) { _ in } } }
        .fullScreenCover(isPresented: Binding(get: { enlarged != nil }, set: { if !$0 { enlarged = nil } }), onDismiss: { if deleted { dismiss() } }) {
            if let enlarged {
                Gallery(visit: item, index: enlarged) { deleted = $0.remainder == nil }
                    .navigationTransition(.zoom(sourceID: enlarged, in: transition))
            }
        }
    }

    private func thumbnail(_ photo: Photo, index: Int) -> some View {
        Button { enlarged = index } label: {
            Picture(photo: photo, pixels: index == 0 ? 1200 : 400)
                .clipShape(.rect(cornerRadius: index == 0 ? 14 : 8))
                .matchedTransitionSource(id: index, in: transition)
        }.buttonStyle(.plain).accessibilityLabel("照片 \(index + 1)")
    }
}

struct Gallery: View {
    @State var visit: Visit
    @State var index: Int
    let completed: (Removal) -> Void
    @State private var pending: Removal?
    @Environment(Journal.self) private var journal
    var photos: [Photo] { visit.photos }
    @Environment(\.dismiss) var dismiss
    @State private var zoomed = false
    @GestureState private var offset: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(photos.indices, id: \.self) { n in
                    LargePicture(photo: photos[n], active: n == index, zoomed: $zoomed).tag(n)
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
                .offset(y: offset)
                .simultaneousGesture(DragGesture().updating($offset) { drag, state, _ in
                    if !zoomed, drag.translation.height > abs(drag.translation.width) { state = drag.translation.height }
                }.onEnded { drag in
                    if !zoomed, drag.translation.height > max(95, abs(drag.translation.width)) { dismiss() }
                })
            VStack {
                HStack {
                    Text("\(index + 1) / \(photos.count)").monospacedDigit()
                    Spacer()
                    Button {
                        pending = Removal(visit: visit, indices: [index])
                    } label: {
                        Image(systemName: "trash").font(.headline)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel(photos.count == 1 ? "删除整段回忆" : "移除这张照片")
                        .disabled(journal.busy)
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.headline)
                            .frame(width: 36, height: 36).background(.black.opacity(0.58), in: Circle())
                            .frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .accessibilityLabel("关闭")
                }.padding(.horizontal, 16).padding(.vertical, 8)
                    .background(LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
                Spacer()
            }.foregroundStyle(.white)
        }.confirmRemoval($pending) { result in completed(result); dismiss() }
        .preferredColorScheme(.dark).onChange(of: index) { zoomed = false }
    }
}

struct LargePicture: View {
    let photo: Photo
    let active: Bool
    @Binding var zoomed: Bool
    @State private var image: UIImage?
    @State private var issue: PhotoIssue?
    @State private var progress: Double?
    @State private var loaded = false
    @State private var attempt = 0

    private struct Request: Equatable {
        let photo: Photo
        let active: Bool
        let attempt: Int
    }

    var body: some View {
        ZStack {
            if let image { ZoomPhoto(image: image, zoomed: $zoomed) }
            if let issue {
                VStack(spacing: 12) {
                    Text(issue.rawValue).font(.subheadline).multilineTextAlignment(.center)
                    Button("重试", systemImage: "arrow.clockwise") { attempt += 1 }
                        .buttonStyle(.bordered)
                }
                .padding(16).background(.black.opacity(0.78), in: .rect(cornerRadius: 16))
                .padding(24).frame(maxHeight: .infinity, alignment: image == nil ? .center : .bottom)
            } else if !loaded && active {
                HStack {
                    ProgressView().tint(.white)
                    if let progress {
                        Text("正在从 iCloud 加载 \(Int(progress * 100))%").font(.caption.monospacedDigit())
                    }
                }.padding(12).background(.black.opacity(0.6), in: Capsule())
                    .padding(.bottom, 30).frame(maxHeight: .infinity, alignment: image == nil ? .center : .bottom)
            }
        }
        .foregroundStyle(.white)
        .task(id: Request(photo: photo, active: active, attempt: attempt)) {
            guard active else { return }
            loaded = false
            issue = nil
            progress = nil
            if attempt == 0 { image = nil }
            if case .asset = photo, image == nil {
                for size: CGFloat in [1200, 400, 220] {
                    let preview = await Images.load(photo, pixels: size)
                    guard !Task.isCancelled else { return }
                    if let preview { image = preview; break }
                }
            }
            for await event in await Images.fullScreen(photo) {
                guard !Task.isCancelled else { return }
                switch event {
                case .downloading(let value): progress = value
                case .ready(let value): image = value; loaded = true
                case .failed(let failure): issue = failure
                }
            }
        }
    }
}

struct ZoomPhoto: UIViewRepresentable {
    let image: UIImage
    @Binding var zoomed: Bool
    func makeCoordinator() -> Coordinator { Coordinator($zoomed) }
    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.maximumZoomScale = 5
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFit
        view.frame = scroll.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.addSubview(view)
        scroll.delegate = context.coordinator
        context.coordinator.photo = view
        return scroll
    }
    func updateUIView(_ uiView: UIScrollView, context: Context) {
        guard let view = context.coordinator.photo, view.image !== image else { return }
        view.image = image
    }
    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var photo: UIImageView?
        var zoomed: Binding<Bool>
        init(_ zoomed: Binding<Bool>) { self.zoomed = zoomed }
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { photo }
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            zoomed.wrappedValue = scrollView.zoomScale > 1.01
        }
    }
}
