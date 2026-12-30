import SwiftUI
import PhotosUI
import MapKit

struct Editor: View {
    @Environment(Journal.self) var journal
    @Environment(\.dismiss) var dismiss
    let original: Visit?
    let onSave: (Visit) -> Void
    @State private var draft: Visit
    @State private var selection = [PhotosPickerItem]()
    @State private var keep = false
    @State private var working = false
    @StateObject private var location = CurrentLocation()
    @State private var manualPoint = false
    @State private var placeEdited = false
    @State private var picking = false
    @State private var warning: String?

    init(original: Visit?, onSave: @escaping (Visit) -> Void) {
        self.original = original
        self.onSave = onSave
        _draft = State(initialValue: original ?? Visit(date: Date(), point: nil, photos: []))
    }

    @State private var requiresCopy = false
    @State private var readingMetadata = false

    private func asset(for item: PhotosPickerItem) -> PHAsset? {
        guard Album.permitted, let id = item.itemIdentifier else { return nil }
        return PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }

    var body: some View {
        Form {
            if journal.demo && original == nil {
                Section("示例模式") {
                    Text("选择一张杭州示例照片试写。退出体验后，示例中的修改会清除。")
                    HStack {
                        ForEach(Visit.examples) { item in
                            if let pic = item.photos.first {
                                Button {
                                    draft.photos = [pic]
                                    draft.date = item.date
                                    if !manualPoint {
                                        draft.point = item.point
                                        if !placeEdited { draft.place = item.place }
                                        draft.region = item.region
                                    }
                                } label: {
                                    Picture(photo: pic, pixels: 180).frame(height: 54)
                                        .clipShape(.rect(cornerRadius: 8))
                                        .overlay(alignment: .topTrailing) {
                                            if draft.photos == [pic] {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .symbolRenderingMode(.palette)
                                                    .foregroundStyle(.white, Color(uiColor: Palette.indigo))
                                                    .background(.white, in: Circle()).padding(3)
                                            }
                                        }
                                }.buttonStyle(.plain)
                                .accessibilityLabel(item.place)
                                .accessibilityAddTraits(draft.photos == [pic] ? .isSelected : [])
                            }
                        }
                    }
                }
            } else if original == nil {
                Section {
                    PhotosPicker(selection: $selection, maxSelectionCount: 30, selectionBehavior: .ordered,
                                 matching: .images, preferredItemEncoding: .current, photoLibrary: .shared()) {
                        Label(selection.isEmpty ? "选择照片" : "已选 \(selection.count) 张 · 重新选择", systemImage: "photo.stack")
                    }
                    if !selection.isEmpty {
                        Toggle("在本机独立保存照片", isOn: $keep).disabled(requiresCopy)
                        if readingMetadata { ProgressView("正在读取拍摄时间和位置") }
                    }
                } footer: {
                    if requiresCopy { Text("部分照片没有相册读取权限，需要将所选图像复制到应用内。") }
                    else { Text("关闭时仅引用系统相册。开启后将额外占用本机空间。") }
                }
            } else if let photo = draft.photos.first {
                Picture(photo: photo).frame(height: 145).clipShape(.rect(cornerRadius: 15))
                    .listRowInsets(EdgeInsets())
            }
            Section {
                TextField("给这段回忆起个名字", text: $draft.title)
                DatePicker("时间", selection: Binding(get: { draft.date ?? Date() }, set: { draft.date = $0 }),
                           displayedComponents: [.date, .hourAndMinute])
            }
            .disabled(readingMetadata)
            Section {
                TextField("地点名称", text: Binding(get: { draft.place }, set: {
                    placeEdited = true
                    draft.place = $0
                }))
                LocateButton(location: location) { point in
                    setPoint(point)
                    Task { await lookup(point) }
                }
                Button { location.cancel(); picking = true } label: {
                    Label(draft.point == nil ? "在地图上选点" : "在地图上调整位置", systemImage: "map")
                        .frame(minHeight: 44)
                }
                if let point = draft.point {
                    if let region = draft.region, !region.path.isEmpty {
                        Label(region.path, systemImage: "mappin.and.ellipse").font(.subheadline)
                    } else {
                        Button("识别所在城市", systemImage: "building.2") {
                            location.cancel()
                            Task { await lookup(point) }
                        }
                    }
                    Button("移除定位", systemImage: "location.slash", role: .destructive) {
                        location.cancel()
                        manualPoint = true
                        draft.point = nil
                        draft.region = nil
                    }
                }
            } header: { Text("地点") }
            footer: {
                Text("使用当前位置或识别城市时，会向 Apple 查询地名。也可以只填地点名称。")
            }
            .disabled(readingMetadata)
            Section("故事") {
                TextField("有什么想留给以后的自己？", text: $draft.note, axis: .vertical)
                    .lineLimit(5...12)
            }
        }
        .journalBackground()
        .onDisappear { location.cancel() }
        .task(id: selection) {
            location.cancel()
            readingMetadata = false
            guard original == nil, !journal.demo, let first = selection.first else { return }
            requiresCopy = selection.contains { asset(for: $0) == nil }
            if requiresCopy { keep = true }
            if !manualPoint { draft.region = nil }
            if let item = asset(for: first) {
                readingMetadata = false
                draft.date = item.creationDate ?? Date()
                if !manualPoint { draft.point = item.location.map { Point($0.coordinate) } }
            } else {
                readingMetadata = true
                draft.date = Date()
                if !manualPoint { draft.point = nil }
                let bytes = try? await first.loadTransferable(type: Data.self)
                guard !Task.isCancelled else { return }
                if let bytes {
                    let info = PhotoMetadata(data: bytes)
                    draft.date = info.date ?? Date()
                    if !manualPoint { draft.point = info.point }
                }
                readingMetadata = false
            }
        }
        .sheet(isPresented: $picking) {
            LocationEditor(point: Binding(get: { draft.point }, set: {
                if let point = $0 { setPoint(point) }
            }))
        }
        .navigationTitle(original == nil ? "新建回忆" : "编辑回忆")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(working)
        .interactiveDismissDisabled(working)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(working) }
            ToolbarItem(placement: .confirmationAction) {
                if working { ProgressView() }
                else {
                    Button("保存") { Task { await commit() } }
                        .disabled((selection.isEmpty && draft.photos.isEmpty) || journal.busy || readingMetadata || location.busy)
                }
            }
        }
        .alert("提示", isPresented: Binding(get: { warning != nil }, set: { if !$0 { warning = nil } })) {
            Button("好") { warning = nil }
        } message: { Text(warning ?? "") }
    }

    private func setPoint(_ point: Point) {
        manualPoint = true
        if !placeEdited && draft.point != point { draft.place = "" }
        draft.point = point
        draft.region = nil
    }

    @MainActor private func lookup(_ point: Point) async {
        working = true
        defer { working = false }
        do {
            let location = CLLocation(latitude: point.lat, longitude: point.lon)
            let marks = try await CLGeocoder().reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "zh_CN"))
            guard draft.point == point else { return }
            guard let mark = marks.first else { warning = "未能识别这个位置。"; return }
            draft.region = RegionName(country: mark.country ?? "", province: mark.administrativeArea ?? "",
                                      city: mark.locality ?? mark.subAdministrativeArea ?? "")
            if draft.place.isEmpty { draft.place = mark.name ?? mark.locality ?? "" }
        } catch { warning = "位置已标记，暂时无法识别地名，可以手动填写。" }
    }

    @MainActor private func commit() async {
        working = true
        var created = [URL]()
        var success = false
        defer {
            working = false
            if !success { for path in created { try? FileManager.default.removeItem(at: path) } }
        }
        do {
            var entry = draft
            for item in selection {
                let source = asset(for: item)
                if !keep, let id = source?.localIdentifier {
                    entry.photos.append(.asset(id))
                } else {
                    guard keep, let data = try await item.loadTransferable(type: Data.self) else {
                        warning = "无法读取所选照片，请检查权限或下载原图。"
                        return
                    }
                    let name = UUID().uuidString
                    let path = Files.root.appending(path: name)
                    try await Task.detached { try Files.write(data, to: path) }.value
                    created.append(path)
                    entry.photos.append(.file(name, originalID: source?.localIdentifier))
                }
            }
            entry.title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
            entry.place = entry.place.trimmingCharacters(in: .whitespacesAndNewlines)
            success = await journal.save(entry)
            if success { onSave(entry); dismiss() }
            else { warning = journal.error ?? "相册正在整理，请稍后再试。" }
        } catch { warning = error.localizedDescription }
    }
}

struct LocationEditor: View {
    @Binding var point: Point?
    @Environment(\.dismiss) var dismiss
    @State private var camera: MapCameraPosition
    @StateObject private var locator = CurrentLocation()
    @State private var center: CLLocationCoordinate2D
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var finding = false
    @State private var noMatches = false
    @State private var requestID = UUID()

    init(point: Binding<Point?>) {
        _point = point
        let initial = point.wrappedValue?.coordinate ?? CLLocationCoordinate2D(latitude: 34, longitude: 108)
        _center = State(initialValue: initial)
        let span = point.wrappedValue == nil ? 4_000_000.0 : 1800
        _camera = State(initialValue: .region(.init(center: initial, latitudinalMeters: span, longitudinalMeters: span)))
    }

    var body: some View {
        NavigationStack {
            Map(position: $camera, interactionModes: [.pan, .zoom])
                .onMapCameraChange(frequency: .continuous) { center = $0.camera.centerCoordinate }
                .overlay {
                    Image(systemName: "mappin.circle.fill").font(.system(size: 38))
                        .foregroundStyle(.white, Color(uiColor: Palette.indigo)).shadow(radius: 3).offset(y: -19).allowsHitTesting(false)
                }
                .safeAreaInset(edge: .top) {
                    VStack(spacing: 0) {
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("搜索城市、街道或地点", text: $query)
                                .submitLabel(.search)
                                .onSubmit { search() }
                                .onChange(of: query) { resetResults() }
                            if finding { ProgressView() }
                            else { Button("搜索") { search() }.frame(minWidth: 44, minHeight: 44).disabled(query.isEmpty) }
                        }.padding(.horizontal, 12).frame(minHeight: 52)
                        if noMatches {
                            Text("未找到地点，请检查网络或更换关键词").font(.caption).padding(.bottom, 12)
                        }
                        ForEach(results.indices, id: \.self) { i in
                            let item = results[i]
                            Divider()
                            Button {
                                locator.cancel()
                                let location = item.placemark.coordinate
                                center = location
                                camera = .region(.init(center: location, latitudinalMeters: 900, longitudinalMeters: 900))
                                query = item.name ?? query
                                resetResults()
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.name ?? "选取地点").font(.headline)
                                    Text(item.placemark.title ?? "").lineLimit(1).font(.caption)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                            }.buttonStyle(.plain)
                        }
                    }.background(Palette.paper, in: .rect(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 2).padding(12)
                }
                .safeAreaInset(edge: .bottom) {
                    LocateButton(location: locator) { point in
                        resetResults()
                        query = ""
                        center = point.coordinate
                        camera = .region(.init(center: center, latitudinalMeters: 800, longitudinalMeters: 800))
                    }
                    .font(.headline).padding(.horizontal, 18).padding(.vertical, 4)
                    .background(Palette.card, in: Capsule()).shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    .padding(.bottom, 12)
                }
                .onDisappear { locator.cancel() }
                .navigationTitle("将地图移到标记下方").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("选定") { point = Point(center); dismiss() }.disabled(locator.busy)
                    }
                }
        }
    }

    private func resetResults() {
        requestID = UUID()
        results = []
        noMatches = false
        finding = false
    }

    private func search() {
        resetResults()
        let id = requestID
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        finding = true
        Task {
            let items = try? await MKLocalSearch(request: request).start().mapItems
            guard id == requestID else { return }
            results = Array((items ?? []).prefix(4))
            noMatches = results.isEmpty
            finding = false
        }
    }
}

private struct LocateButton: View {
    @ObservedObject var location: CurrentLocation
    @Environment(\.openURL) private var openURL
    let use: (Point) -> Void

    var body: some View {
        Button {
            location.busy ? location.cancel() : location.request(use)
        } label: {
            HStack {
                if location.busy {
                    ProgressView()
                    Text("定位中…")
                    Spacer()
                    Text("取消")
                } else {
                    Label("使用当前位置", systemImage: "location.fill")
                }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }

        .alert("未能定位", isPresented: Binding(get: { location.error != nil }, set: {
            if !$0 { location.error = nil }
        })) {
            if location.needsSettings {
                Button("打开设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Button("知道了", role: .cancel) {}
        } message: { Text(location.error ?? "") }
    }
}
