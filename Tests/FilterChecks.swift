import Foundation

@main
struct FilterChecks {
    static func main() {
        let shots = ["a", "b", "c", "d"].map { Shot(id: $0, date: nil, point: nil) }
        var edited = Visit(id: "scan-a", date: nil, point: Point(lat: 1, lon: 2), photos: [.asset("a")])
        edited.note = "保留我的故事"
        let manual = Visit(date: nil, point: nil, photos: [.asset("manual")], note: "   ")
        let favorite = Visit(id: "scan-b", date: nil, point: nil, photos: [.asset("b")], favorite: true)
        let previouslyEdited = Visit(id: "scan-c", date: nil, point: nil, photos: [.asset("c")])
        let saved = [edited, favorite, previouslyEdited, manual]
        let visits = Timeline.build(shots, edits: saved)
        precondition(MemoryFilter.all.apply(to: visits, saved: saved) == visits)
        precondition(MemoryFilter.automatic.apply(to: visits, saved: saved).map(\.id) == ["scan-d"])
        precondition(MemoryFilter.unplaced.apply(to: visits, saved: saved).count == 4)
        precondition(MemoryFilter.stories.apply(to: visits, saved: saved) == [edited])
        print("PASS: timeline filters protect manual, edited, favorited and previously saved visits")
    }
}
