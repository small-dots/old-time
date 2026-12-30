import SwiftUI

struct Statistics: View {
    @Environment(Journal.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showRegions = false

    var body: some View {
        let visits = journal.visits
        let totals = Totals(visits)
        let byYear = Dictionary(grouping: visits, by: \.year)
        let regions = Dictionary(grouping: visits.filter { $0.region != nil }) { $0.region?.path ?? "" }
        List {
            Section {
                summary(visits, totals)
                    .listRowInsets(EdgeInsets())
            }
            if totals.pending > 0 {
                Section {
                    NavigationLink {
                        VisitList(title: "待整理", entries: visits.filter { $0.point == nil })
                    } label: {
                        Label("为 \(totals.pending) 段回忆补上地点", systemImage: "mappin.and.ellipse")
                            .frame(minHeight: 44)
                    }
                }
            }
            if !totals.years.isEmpty {
                Section {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 12) {
                            ForEach(totals.years, id: \.self) { year in
                                let entries = byYear[year] ?? []
                                NavigationLink {
                                    VisitList(title: String(year), entries: entries)
                                } label: {
                                    yearCover(year, entries)
                                }.buttonStyle(.plain)
                            }
                        }.scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollIndicators(.hidden)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                } header: { sectionTitle("按年份回看") }
            }
            Section {
                DisclosureGroup(isExpanded: $showRegions) {
                    ForEach(regions.keys.sorted(), id: \.self) { key in
                        let entries = regions[key] ?? []
                        NavigationLink {
                            VisitList(title: key, entries: entries)
                        } label: {
                            HStack {
                                if let photo = entries.first?.photos.first {
                                    Picture(photo: photo, pixels: 150).frame(width: 48, height: 48)
                                        .clipShape(.rect(cornerRadius: 10))
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(key).font(.subheadline.weight(.medium))
                                    Text("\(entries.count) 段回忆").font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical, 4)
                        }
                    }
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(regions.isEmpty ? "还没有识别到城市" : "去过 \(totals.cities) 座城市").font(.headline)
                            Text("\(totals.countries) 个国家或地区 · \(totals.provinces) 个省或州")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "globe.asia.australia.fill").foregroundStyle(Palette.accent) }
                    .padding(.vertical, 8)
                }.disabled(regions.isEmpty)
            } header: { sectionTitle("我的足迹") }
            footer: { Text("仅统计已识别的地区。在「更多操作」中编辑回忆，点「识别所在城市」可补充。") }
            if !journal.demo { albumTools }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(18)
        .journalBackground()
        .navigationTitle("足迹统计").navigationBarTitleDisplayMode(.inline)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.headline).foregroundStyle(Palette.ink).textCase(nil)
    }

    private func summary(_ visits: [Visit], _ totals: Totals) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer(minLength: 44)
            if let first = visits.compactMap(\.date).min() {
                Text("从 " + first.formatted(.dateTime.year().month().day()) + " 开始")
                    .font(.subheadline.weight(.medium))
            }
            Text("\(totals.mapped) 段足迹").font(.system(.largeTitle, design: .rounded).bold())
            Text("\(totals.photoCount) 张照片  ·  \(totals.years.count) 年有记录").font(.subheadline)
        }
        .padding(20).foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Palette.action
                if let photo = visits.first(where: { !$0.photos.isEmpty })?.photos.first {
                    Picture(photo: photo)
                }
                LinearGradient(colors: [.black.opacity(0.04), Color(red: 0.07, green: 0.05, blue: 0.22).opacity(0.9)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func yearCover(_ year: Int, _ entries: [Visit]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 50)
            Text(String(year)).font(.system(.title2, design: .rounded).bold())
            Text("\(entries.count) 段回忆").font(.caption.weight(.medium))
        }.foregroundStyle(.white).padding(12)
        .frame(minWidth: 114, minHeight: 144, alignment: .bottomLeading)
        .background {
            ZStack {
                Palette.action
                if let photo = entries.first?.photos.first { Picture(photo: photo, pixels: 420) }
                LinearGradient(colors: [.clear, .black.opacity(0.2), .black.opacity(0.92)], startPoint: .top, endPoint: .bottom)
            }
        }.clipShape(.rect(cornerRadius: 16))
    }

    private var albumTools: some View {
        Section {
            NavigationLink { BackupScreen() } label: {
                Label("本地备份与恢复", systemImage: "externaldrive").frame(minHeight: 44)
            }
            if journal.limited || journal.denied {
                Button("管理相册访问权限", systemImage: "gearshape") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }.frame(minHeight: 44)
            }
            if journal.busy { ScanProgress() }
            else {
                Button("扫描授权相册", systemImage: "photo.stack") {
                    Task { await journal.scan(all: true); dismiss() }
                }.frame(minHeight: 44).disabled(journal.denied)
            }
        } header: { sectionTitle("相册与备份") }
        footer: { Text("照片默认保留在系统相册，故事保存在本机。") }
    }
}
