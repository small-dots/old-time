import Foundation

/// A short, stable route through the current year filter. The shuffled sample is
/// bounded even for people with tens of thousands of individual visits.
struct MemoryTour: Equatable {
    static let duration: TimeInterval = 6
    let stops: [String]
    private(set) var index = 0
    private(set) var started: Date?
    private var elapsed: TimeInterval = 0

    var current: String { stops[index] }
    var running: Bool { started != nil }
    var finished: Bool { !running && index == stops.count - 1 && elapsed >= Self.duration }

    init?(visits: [Visit], startingAt id: String, now: Date = Date()) {
        guard visits.count > 1, let start = visits.firstIndex(where: { $0.id == id }) else { return nil }
        // Partial Fisher-Yates over a virtual array, with the starting visit removed.
        var swaps = [start: visits.count - 1]
        var route = [id]
        for end in stride(from: visits.count - 2, through: max(0, visits.count - 12), by: -1) {
            let pick = Int.random(in: 0...end)
            route.append(visits[swaps[pick] ?? pick].id)
            swaps[pick] = swaps[end] ?? end
        }
        stops = route
        started = now
    }

    func progress(at now: Date) -> Double {
        let delta = started.map { max(0, now.timeIntervalSince($0)) } ?? 0
        return min(1, (elapsed + delta) / Self.duration)
    }

    mutating func pause(at now: Date = Date()) {
        guard running else { return }
        elapsed = progress(at: now) * Self.duration
        started = nil
    }

    mutating func resume(at now: Date = Date()) {
        guard !running else { return }
        if finished { index = 0; elapsed = 0 }
        started = now
    }

    mutating func move(to next: Int, now: Date = Date()) {
        guard stops.indices.contains(next) else { return }
        index = next
        elapsed = 0
        if running { started = now }
    }

    mutating func advance(at now: Date = Date()) {
        guard running else { return }
        if index + 1 < stops.count { move(to: index + 1, now: now) }
        else { elapsed = Self.duration; started = nil }
    }
}
