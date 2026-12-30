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
