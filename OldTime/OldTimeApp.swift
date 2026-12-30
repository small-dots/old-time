import SwiftUI

@main
struct RealmeApp: App {
    @State private var journal = Journal()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if journal.ready { Atlas() }
                else { Welcome() }
            }
            .environment(journal)
            .tint(Palette.accent)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .task { await journal.start() }
            .onChange(of: phase) { _, new in
                if new == .active, journal.ready, !journal.demo, !journal.busy {
                    Task { await journal.scan(all: false) }
                }
            }
            .alert("操作未完成", isPresented: Binding(get: { journal.error != nil },
                                              set: { if !$0 { journal.error = nil } })) {
                Button("好") { journal.error = nil }
            } message: { Text(journal.error ?? "") }
        }
    }
}

struct Welcome: View {
    @Environment(Journal.self) var journal
    var body: some View {
        VStack(spacing: 16) {
            Picture(photo: .example("west"), pixels: 1200)
                .clipShape(RoundedRectangle(cornerRadius: 24))
            VStack(alignment: .leading, spacing: 10) {
                Text("把回忆放回地图").font(.system(.title, design: .serif).weight(.semibold)).foregroundStyle(Palette.ink)
                Text("按拍摄时间和地点整理你授权的照片。原图留在系统相册，故事保存在这台设备上。")
                    .font(.callout).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
            if journal.busy { ScanProgress() }
            else {
                Button { Task { await journal.scan(all: true) } } label: {
                    Label("整理手机相册", systemImage: "photo.stack")
                        .font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 52)
                        .background(Palette.action, in: .rect(cornerRadius: 14))
                }.buttonStyle(.plain)
                HStack {
                    Button("看杭州示例", systemImage: "map") { journal.showDemo() }
                    Spacer()
                    Button("手动记录", systemImage: "square.and.pencil") { Task { await journal.scan(all: false) } }
                }.font(.subheadline.weight(.medium)).padding(.horizontal, 6).buttonStyle(WelcomeAction())
            }
        }.padding(22).frame(maxWidth: 480)
            .background(Palette.paper.ignoresSafeArea())
    }
}

struct ScanProgress: View {
    @Environment(Journal.self) var journal
    var body: some View {
        if let (n, total) = journal.progress {
            ProgressView("正在整理  \(n) / \(total)", value: Double(n), total: Double(total))
        } else { ProgressView("正在整理回忆") }
    }
}

private struct WelcomeAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Palette.accent)
            .frame(minHeight: 44).contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}
