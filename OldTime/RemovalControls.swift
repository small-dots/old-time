import SwiftUI

extension View {
    func confirmRemoval(_ pending: Binding<Removal?>, completed: @escaping (Removal) -> Void) -> some View {
        modifier(RemovalConfirmation(pending: pending, completed: completed))
    }
}

private struct RemovalConfirmation: ViewModifier {
    @Environment(Journal.self) private var journal
    @Binding var pending: Removal?
    let completed: (Removal) -> Void
    @State private var failure: String?

    func body(content: Content) -> some View {
        content.alert(pending?.title ?? "", isPresented: Binding(get: { pending != nil }, set: {
            if !$0 { pending = nil }
        }), presenting: pending) { action in
            Button("取消", role: .cancel) {}
            Button(action.remainder == nil ? "删除回忆" : "移除照片", role: .destructive) {
                Task {
                    do {
                        try await journal.remove(action)
                        completed(action)
                    } catch { failure = error.localizedDescription }
                }
            }
        } message: { Text($0.message) }
        .alert("未能删除", isPresented: Binding(get: { failure != nil }, set: {
            if !$0 { failure = nil }
        })) { Button("知道了") {} } message: { Text(failure ?? "") }
    }
}

struct PhotoSelection: View {
    @State var visit: Visit
    let completed: (Removal) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(Journal.self) private var journal
    @State private var selected = Set<Int>()
    @State private var pending: Removal?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 4)], spacing: 4) {
                    ForEach(visit.photos.indices, id: \.self) { index in
                        Button {
                            if !selected.insert(index).inserted { selected.remove(index) }
                        } label: {
                            Picture(photo: visit.photos[index], pixels: 320)
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: selected.contains(index) ? "checkmark.circle.fill" : "circle")
                                        .font(.title2).symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, Color(uiColor: Palette.indigo))
                                        .background(.black.opacity(0.35), in: Circle()).padding(6)
                                }
                        }.buttonStyle(.plain).accessibilityLabel("照片 \(index + 1)")
                            .accessibilityAddTraits(selected.contains(index) ? .isSelected : [])
                    }
                }.padding(8)
            }
            .navigationTitle("选择要移除的照片").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .bottomBar) {
                    Button("移除所选（\(selected.count)）", systemImage: "trash", role: .destructive) {
                        pending = Removal(visit: visit, indices: selected)
                    }.disabled(selected.isEmpty || journal.busy)
                }
            }
            .confirmRemoval($pending) { result in completed(result); dismiss() }
        }
    }
}
