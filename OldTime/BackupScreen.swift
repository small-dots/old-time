import SwiftUI
import UniformTypeIdentifiers

struct BackupScreen: View {
    @Environment(Journal.self) private var journal
    @State private var importing = false
    @State private var exporting = false
    @State private var file: URL?
    @State private var staged: Backup.Staged?
    @State private var working = false
    @State private var message: String?
    @State private var visible = false

    var body: some View {
        let entries = journal.savedStories
        let photos = Set(entries.flatMap(\.photos))
        let copies = Set(photos.compactMap { photo -> String? in
            if case .file(let name, _) = photo { return name }
            return nil
        }).count
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("\(entries.count) 段回忆", systemImage: "externaldrive.fill")
                        .font(.title2.bold()).foregroundStyle(Palette.accent)
                    Text("包含手动记录、编辑过或珍藏的回忆").font(.subheadline)
                    Text("\(copies) 张独立照片 · \(photos.count - copies) 张相册引用")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding(.vertical, 10)
            } header: { Text("备份范围") }
            footer: {
                Text("仅引用的照片只保存相册标识。换机、删除原图或收回权限后，可能无法显示。未编辑的自动足迹可重新扫描生成。")
            }
            Section {
                Button { export(entries) } label: {
                    Label("导出备份到文件", systemImage: "arrow.up.doc").frame(minHeight: 44)
                }.disabled(entries.isEmpty)
                Button { importing = true } label: {
                    Label("从文件恢复", systemImage: "arrow.down.doc").frame(minHeight: 44)
                }
            } footer: {
                Text("备份包含故事、位置和独立保存的照片，未加密。建议保存到“我的 iPhone”或自己的移动硬盘。")
            }
            if working { ProgressView("正在处理备份…") }
        }
        .journalBackground()
        .disabled(working || journal.busy)
        .navigationTitle("本地备份与恢复").navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(working)
        .navigationBarBackButtonHidden(working)
        .onAppear { visible = true }
        .onDisappear { visible = false; cleanup() }
        .sheet(isPresented: $exporting, onDismiss: { discardFile() }) {
            if let file {
                BackupDestination(url: file) { saved in
                    exporting = false
                    if saved { message = "已导出备份。" }
                }.ignoresSafeArea()
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "otbackup") ?? .data]) { result in
            do { stage(try result.get()) } catch { message = error.localizedDescription }
        }
        .alert("合并备份？", isPresented: Binding(get: { staged != nil }, set: { _ in }), presenting: staged) { value in
            Button("取消", role: .cancel) { cleanup() }
            Button("合并记录") {
                staged = nil
                working = true
                Task {
                    defer { value.cleanUp(); working = false }
                    do {
                        let n = try await journal.restore(value)
                        message = "已恢复 \(n) 条记录。"
                    } catch { message = error.localizedDescription }
                }
            }
        } message: { value in
            Text("将新增 \(value.entries.count) 条，跳过 \(value.skipped) 条已有记录。保留本机已有内容。")
        }
        .alert("本地备份", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") { message = nil }
        } message: { Text(message ?? "") }
    }

    private func discardFile() {
        if let file { try? FileManager.default.removeItem(at: file) }
        file = nil
    }

    private func cleanup() {
        staged?.cleanUp()
        staged = nil
        discardFile()
    }

    private func export(_ entries: [Visit]) {
        working = true
        let name = "realme-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(6)).otbackup"
        let url = FileManager.default.temporaryDirectory.appending(path: name)
        Task {
            defer { working = false }
            do {
                try await Task.detached { try Backup.export(entries, root: Files.root, to: url) }.value
                guard visible else { try? FileManager.default.removeItem(at: url); return }
                file = url
                exporting = true
            } catch { message = error.localizedDescription }
        }
    }

    private func stage(_ url: URL) {
        working = true
        let ids = Set(journal.savedStories.map(\.id))
        Task {
            defer { working = false }
            do {
                let preview = try await Task.detached {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    return try Backup.stage(url, existing: ids)
                }.value
                if preview.entries.isEmpty || !visible {
                    preview.cleanUp()
                    message = "没有新记录，已跳过 \(preview.skipped) 条。"
                } else { staged = preview }
            } catch { message = error.localizedDescription }
        }
    }
}

private struct BackupDestination: UIViewControllerRepresentable {
    let url: URL
    let complete: (Bool) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(complete) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let complete: (Bool) -> Void
        init(_ complete: @escaping (Bool) -> Void) { self.complete = complete }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { complete(false) }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            complete(!urls.isEmpty)
        }
    }
}
