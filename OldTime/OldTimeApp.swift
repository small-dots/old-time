import SwiftUI

@main
struct OldTimeApp: App {
    @State private var journal = Journal()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if journal.ready { Atlas() }
                else { Welcome() }
            }
            .environment(journal)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .task { await journal.start() }
            .onChange(of: phase) { _, new in
                if new == .active, journal.ready, !journal.demo, !journal.busy {
                    Task { await journal.scan(all: false) }
                }
            }
            .alert("旧时光", isPresented: Binding(get: { journal.error != nil },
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
            GeometryReader { proxy in
                Image("west.jpg").resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .overlay(alignment: .bottomLeading) {
                        Text("Old Time").font(.system(size: 48, weight: .medium, design: .serif))
                            .foregroundStyle(.white).shadow(radius: 9).padding(24)
                    }
            }.clipShape(RoundedRectangle(cornerRadius: 32))
            VStack(alignment: .leading, spacing: 10) {
                Text("把回忆放回地图").font(.title.bold())
                Text("按拍摄时间和地点整理你授权的照片。原图留在系统相册，故事保存在这台设备上。")
                    .font(.callout).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
            if journal.busy { ScanProgress() }
            else {
                Button { Task { await journal.scan(all: true) } } label: {
                    Text("整理手机相册").bold().frame(maxWidth: .infinity).padding(.vertical, 8)
                }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                HStack {
                    Button("先看杭州示例") { journal.showDemo() }
                    Spacer()
                    Button("先手动记录") { Task { await journal.scan(all: false) } }
                }.font(.subheadline).padding(.horizontal, 10)
            }
        }.padding(22).frame(maxWidth: 480)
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
