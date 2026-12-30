import Foundation

@main
struct TourChecks {
    static func main() {
        let start = Date(timeIntervalSince1970: 100)
        let visits = (0..<100).map { Visit(id: String($0), date: start, point: nil, photos: []) }
        precondition(MemoryTour(visits: [], startingAt: "0") == nil)
        precondition(MemoryTour(visits: [visits[0]], startingAt: "0") == nil)
        precondition(MemoryTour(visits: visits, startingAt: "missing") == nil)
        for count in 2...100 {
            let sample = Array(visits.prefix(count))
            for visit in sample {
                let tour = MemoryTour(visits: sample, startingAt: visit.id)!
                precondition(tour.current == visit.id && tour.stops.count == min(12, count))
                precondition(Set(tour.stops).count == tour.stops.count)
                precondition(Set(tour.stops).isSubset(of: Set(sample.map(\.id))))
            }
        }
        var route = MemoryTour(visits: visits, startingAt: "20", now: start)!
        route.pause(at: start.addingTimeInterval(3))
        route.advance()
        precondition(!route.running && route.index == 0 && route.progress(at: .distantFuture) == 0.5)
        route.resume(at: start.addingTimeInterval(50))
        precondition(route.progress(at: start.addingTimeInterval(53)) == 1)
        route.advance()
        precondition(route.index == 1 && route.running)
        route.move(to: -1)
        precondition(route.index == 1)
        route.move(to: 11)
        route.advance()
        precondition(route.finished && !route.running && route.index == 11)
        route.resume()
        precondition(route.running && route.current == "20" && route.index == 0)
        print("PASS: shuffled routes, bounds, progress, interruption, replay")
    }
}
