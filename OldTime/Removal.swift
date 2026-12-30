import Foundation

/// Snapshots ensure a later scan cannot silently change what the user confirmed.
struct Removal: Identifiable {
    let id = UUID()
    let visits: [Visit]
    let remainder: Visit?
    let removed: [Photo]

    init(visits: [Visit]) {
        self.visits = visits
        remainder = nil
        removed = visits.flatMap(\.photos)
    }

    init(visit: Visit, indices: Set<Int>) {
        visits = [visit]
        removed = visit.photos.indices.compactMap { indices.contains($0) ? visit.photos[$0] : nil }
        var kept = visit
        kept.photos = visit.photos.indices.compactMap { indices.contains($0) ? nil : visit.photos[$0] }
        // A scan ID must reference an asset present in the exported story.
        if kept.id.hasPrefix("scan-"), !kept.photos.contains(where: { $0.assetID.map { "scan-" + $0 } == kept.id }) {
            kept.id = UUID().uuidString
        }
        remainder = kept.photos.isEmpty ? nil : kept
    }

    var title: String {
        if remainder != nil { return "移除这 \(removed.count) 张照片？" }
        return visits.count == 1 ? "删除整段回忆？" : "删除这 \(visits.count) 段回忆？"
    }

    var message: String {
        let scope = remainder == nil
            ? "将删除所选回忆的故事和全部 \(removed.count) 张照片记录。"
            : "其余照片和故事会保留。"
        let copies = fileNames.isEmpty ? "" : "仅由这些记录使用的独立副本也会删除。"
        return scope + copies + "系统相册原图不受影响，重新扫描不会自动加回。此操作无法撤销。"
    }

    var fileNames: Set<String> { Set(removed.compactMap(\.fileName)) }
}

extension Photo {
    var fileName: String? {
        if case .file(let name, _) = self { return name }
        return nil
    }
}
