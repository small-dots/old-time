import Foundation

enum MemoryFilter: String, CaseIterable {
    case all = "全部"
    case automatic = "自动生成"
    case unplaced = "待补地点"
    case stories = "有故事"

    func apply(to visits: [Visit], saved: [Visit]) -> [Visit] {
        switch self {
        case .all: return visits
        case .automatic:
            // Editing, favoriting or pruning an imported story preserves its scan ID.
            // Check the saved set too, so these stories never enter the cleanup list.
            let protected = Set(saved.map(\.id))
            return visits.filter { $0.id.hasPrefix("scan-") && !protected.contains($0.id) && !$0.favorite }
        case .unplaced: return visits.filter { $0.point == nil }
        case .stories: return visits.filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
    }
}
