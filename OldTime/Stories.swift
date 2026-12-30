import SwiftUI

struct VisitList: View {
    @Environment(Journal.self) var journal
    let title: String
    let entries: [Visit]
    var search = false
    @State private var query = ""

    private var list: some View {
        let latest = Dictionary(uniqueKeysWithValues: journal.visits.map { ($0.id, $0) })
        let live = entries.compactMap { latest[$0.id] }.filter {
            (title != "珍藏" || $0.favorite) && (title != "待整理" || $0.point == nil)
        }
        let items = Timeline.filtered(live, year: nil, query: query)
        return List(items) { item in
            NavigationLink(value: item) {
                HStack(spacing: 14) {
                    if let photo = item.photos.first {
                        Picture(photo: photo, pixels: 220).frame(width: 72, height: 72)
                            .clipShape(.rect(cornerRadius: 13))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.heading).font(.headline).lineLimit(1)
                        Text(item.subtitle).foregroundStyle(.secondary).font(.caption)
                        if !item.note.isEmpty { Text(item.note).font(.caption).lineLimit(1) }
                    }
                }.padding(.vertical, 4)
            }
        }.listStyle(.plain)
        .overlay {
            if items.isEmpty {
                ContentUnavailableView(title == "珍藏" ? "还没有珍藏" : "没有找到回忆",
                                       systemImage: title == "珍藏" ? "heart" : "photo.on.rectangle")
            }
        }
        .navigationTitle(title)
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
    @State private var editing = false
    @State private var enlarged: Int?
    @Namespace private var transition
    var item: Visit { journal.visits.first { $0.id == initial.id } ?? initial }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let cover = item.photos.first {
                    thumbnail(cover, index: 0).frame(height: 280)
                }
                Text(item.heading).font(.title.bold())
                Button {
                    if item.point != nil { locate(item) } else { editing = true }
                } label: {
                    Label(item.subtitle, systemImage: "mappin.and.ellipse").font(.subheadline)
                }
                if !item.note.isEmpty { Text(item.note).lineSpacing(7).textSelection(.enabled) }
                else { Button("写下那天的故事") { editing = true } }
                if item.photos.count > 1 {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(1..<item.photos.count, id: \.self) { i in
                            thumbnail(item.photos[i], index: i).aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(item.place).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    var update = item
                    update.favorite.toggle()
                    Task { await journal.save(update) }
                } label: {
                    Image(systemName: item.favorite ? "heart.fill" : "heart")
                        .foregroundStyle(item.favorite ? Color.pink : .accentColor)
                }.disabled(journal.busy).accessibilityLabel(item.favorite ? "取消珍藏" : "珍藏")
                Button("编辑") { editing = true }
            }
        }
        .sensoryFeedback(.selection, trigger: item.favorite)
        .sheet(isPresented: $editing) { NavigationStack { Editor(original: item) { _ in } } }
        .fullScreenCover(isPresented: Binding(get: { enlarged != nil }, set: { if !$0 { enlarged = nil } })) {
            if let enlarged {
                Gallery(photos: item.photos, index: enlarged)
                    .navigationTransition(.zoom(sourceID: enlarged, in: transition))
            }
        }
    }

    private func thumbnail(_ photo: Photo, index: Int) -> some View {
        Button { enlarged = index } label: {
            Picture(photo: photo, pixels: index == 0 ? 1200 : 400)
                .clipShape(.rect(cornerRadius: index == 0 ? 21 : 10))
                .matchedTransitionSource(id: index, in: transition)
        }.buttonStyle(.plain).accessibilityLabel("照片 \(index + 1)")
    }
}

struct Gallery: View {
    let photos: [Photo]
    @State var index: Int
    @Environment(\.dismiss) var dismiss
    @State private var zoomed = false
    @GestureState private var offset: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(photos.indices, id: \.self) { n in
                    LargePicture(photo: photos[n], zoomed: $zoomed).tag(n)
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
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title) }
                        .accessibilityLabel("关闭")
                }.padding()
                Spacer()
            }.foregroundStyle(.white)
        }.onChange(of: index) { zoomed = false }
    }
}

struct LargePicture: View {
    let photo: Photo
    @Binding var zoomed: Bool
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image { ZoomPhoto(image: image, zoomed: $zoomed) }
            else if failed {
                ContentUnavailableView("照片暂不可用", systemImage: "photo",
                                       description: Text("请检查相册访问权限，或确认照片已下载到本机。"))
                    .preferredColorScheme(.dark)
            } else { ProgressView().tint(.white) }
        }.task(id: photo) {
            let result = await Images.load(photo, pixels: 3000)
            guard !Task.isCancelled else { return }
            image = result
            failed = result == nil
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
    func updateUIView(_ uiView: UIScrollView, context: Context) {}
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

struct Statistics: View {
    @Environment(Journal.self) var journal
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL

    var body: some View {
        let totals = Totals(journal.visits)
        List {
            Section {
                HStack {
                    metric(totals.mapped, "有定位的回忆")
                    metric(totals.photoCount, "照片")
                    metric(totals.years.count, "记录年份")
                }.padding(.vertical, 10)
                if let date = journal.visits.last(where: { $0.date != nil })?.date {
                    LabeledContent("第一张照片", value: date.formatted(.dateTime.year().month().day()))
                }
                NavigationLink {
                    VisitList(title: "待整理", entries: journal.visits.filter { $0.point == nil })
                } label: { LabeledContent("待补地点", value: "\(totals.pending) 条") }
            }
            Section {
                HStack {
                    metric(totals.countries, "国家或地区")
                    metric(totals.provinces, "省份或州")
                    metric(totals.cities, "城市")
                }.padding(.vertical, 8)
                let grouped = Dictionary(grouping: journal.visits.filter { $0.region != nil }) {
                    $0.region?.path ?? ""
                }
                ForEach(grouped.keys.sorted(), id: \.self) { key in
                    let entries = grouped[key] ?? []
                    NavigationLink {
                        VisitList(title: key, entries: entries)
                    } label: { LabeledContent(key, value: "\(entries.count) 条") }
                }
            } header: { Text("已识别地区") }
            footer: { Text("仅统计已查询地区的回忆。打开回忆并点“编辑”可按坐标查询城市。") }
            if !totals.years.isEmpty {
                Section("每年回忆") {
                    ForEach(totals.years, id: \.self) { year in
                        let entries = journal.visits.filter { $0.year == year }
                        NavigationLink {
                            VisitList(title: String(year), entries: entries)
                        } label: {
                            LabeledContent(String(year) + " 年", value: "\(entries.count) 条")
                        }
                    }
                }
            }
            if !journal.demo {
                Section {
                    NavigationLink { BackupScreen() } label: {
                        Label("本地备份与恢复", systemImage: "externaldrive")
                    }
                }
                Section {
                    if journal.limited || journal.denied {
                        Button("管理相册访问权限") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                    if journal.busy { ScanProgress() }
                    else {
                        Button("扫描授权相册") {
                            Task { await journal.scan(all: true); dismiss() }
                        }.disabled(journal.denied)
                    }
                } header: { Text("相册与导入") }
                footer: {
                    Text("只有主动扫描才会加入新照片。原图默认保留在系统相册，删除原图或收回授权后可能无法显示。故事仅保存在本机。")
                }
            }
        }.navigationTitle("足迹统计")
    }

    func metric(_ number: Int, _ title: String) -> some View {
        VStack(spacing: 6) {
            Text(number.formatted()).font(.title2.bold()).monospacedDigit()
            Text(title).foregroundStyle(.secondary).font(.caption)
        }.frame(maxWidth: .infinity)
    }
}
