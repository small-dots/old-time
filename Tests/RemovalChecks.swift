import Foundation

@main
struct RemovalChecks {
    static func main() throws {
        let point = Point(lat: 30, lon: 120)
        let now = Date()
        let shots = ["a", "b", "c"].map { Shot(id: $0, date: now, point: point) }
        var original = Timeline.build(shots, edits: [])[0]
        original.favorite = true
        original.note = "留下的文字"
        let action = Removal(visit: original, indices: [0, 2])
        let kept = action.remainder!
        precondition(UUID(uuidString: kept.id) != nil && kept.photos == [.asset("b")])
        precondition(kept.favorite && kept.note == original.note)
        let ids = Set(action.removed.compactMap(\.assetID))
        let encoded = try JSONEncoder().encode(ids)
        let excluded = try JSONDecoder().decode(Set<String>.self, from: encoded)
        precondition(Timeline.build(shots, edits: [kept], excluding: excluded) == [kept])
        let last = Removal(visit: kept, indices: [0])
        precondition(last.remainder == nil)
        precondition(Timeline.build(shots, edits: [], excluding: excluded.union(last.removed.compactMap(\.assetID))).isEmpty)
        let other = Removal(visit: original, indices: [1])
        precondition(other.remainder?.id == original.id)
        let copy = Visit(date: now, point: point, photos: [.file("copy", originalID: "a")])
        let batch = Removal(visits: [kept, copy])
        precondition(batch.fileNames == ["copy"] && batch.remainder == nil)
        let after = Timeline.build(shots, edits: [], excluding: Set(batch.removed.compactMap(\.assetID)))
        precondition(after.flatMap(\.photos) == [.asset("c")])
        let manual = Visit(date: now, point: point, photos: [.asset("a")])
        precondition(Timeline.build(shots, edits: [manual], excluding: excluded).contains(manual))
        print("PASS: cover, selected photos, last photo, bulk deletion, rescan and explicit re-add")
    }
}
