import Foundation

struct Point: Codable, Hashable, Sendable {
    var lat: Double
    var lon: Double

    func meters(to other: Point) -> Double {
        let radians = Double.pi / 180
        let a = pow(sin((other.lat - lat) * radians / 2), 2)
            + cos(lat * radians) * cos(other.lat * radians)
            * pow(sin((other.lon - lon) * radians / 2), 2)
        return 12_742_000 * asin(sqrt(min(1, a)))
    }
}

enum Photo: Codable, Hashable, Sendable {
    case asset(String)
    case file(String, originalID: String?)
    case example(String)

    var assetID: String? {
        switch self {
        case .asset(let id), .file(_, let id?): return id
        default: return nil
        }
    }
}

struct Shot: Sendable {
    let id: String
    let date: Date?
    let point: Point?
}

struct RegionName: Codable, Hashable, Sendable {
    var country: String
    var province: String
    var city: String

    var path: String {
        [country, province, city].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct Visit: Identifiable, Codable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var date: Date?
    var point: Point?
    var photos: [Photo]
    var place = ""
    var title = ""
    var note = ""
    var favorite = false
    var region: RegionName?

    var heading: String {
        if !title.isEmpty { return title }
        if !place.isEmpty { return place }
        return point == nil ? "待整理" : "照片回忆"
    }

    var year: Int? { date.map { Calendar.current.component(.year, from: $0) } }

    var subtitle: String {
        let time = date?.formatted(.dateTime.year().month().day()) ?? "日期未知"
        let location = place.isEmpty ? (point == nil ? "待补地点" : "\(photos.count) 张照片") : place
        return location + " · " + time
    }
}

enum Timeline {
    static func mapped(_ visits: [Visit], through year: Int?, cumulative: Bool) -> [Visit] {
        visits.filter { item in
            guard item.point != nil else { return false }
            guard let year else { return true }
            guard let dateYear = item.year else { return false }
            return cumulative ? dateYear <= year : dateYear == year
        }
    }

    static func anniversaries(_ visits: [Visit], today: Date = Date(),
                              calendar: Calendar = .current) -> [Visit] {
        let now = calendar.dateComponents([.year, .month, .day], from: today)
        return visits.filter {
            guard let date = $0.date, date < today else { return false }
            let day = calendar.dateComponents([.year, .month, .day], from: date)
            return day.year != now.year && day.month == now.month && day.day == now.day
        }
    }

    // Compare to the first shot so a long walk cannot become one drifting cluster.
    static func build(_ shots: [Shot], edits: [Visit], excluding: Set<String> = [], calendar: Calendar = .current) -> [Visit] {
        var claimed = Set(edits.flatMap { $0.photos.compactMap(\.assetID) })
        let sorted = shots.filter { !excluding.contains($0.id) && claimed.insert($0.id).inserted }
            .sorted { ($0.date ?? .distantPast, $0.id) < ($1.date ?? .distantPast, $1.id) }
        var groups = [Visit]()
        var previous: Date?
        for shot in sorted {
            if let index = groups.indices.last, let anchor = groups[index].point,
               let point = shot.point, let date = shot.date, let previous,
               calendar.isDate(previous, inSameDayAs: date),
               date.timeIntervalSince(previous) <= 3 * 3600, anchor.meters(to: point) <= 180 {
                groups[index].photos.append(.asset(shot.id))
            } else {
                groups.append(Visit(id: "scan-" + shot.id, date: shot.date,
                                    point: shot.point, photos: [.asset(shot.id)]))
            }
            previous = shot.date
        }
        return (groups + edits).sorted {
            ($0.date ?? .distantPast, $0.id) > ($1.date ?? .distantPast, $1.id)
        }
    }

    static func filtered(_ visits: [Visit], year: Int?, query: String = "") -> [Visit] {
        visits.filter { item in
            (year == nil || item.year == year) &&
            (query.isEmpty || [item.title, item.note, item.subtitle, item.region?.path ?? ""].contains {
                $0.localizedCaseInsensitiveContains(query)
            })
        }
    }
}

struct Totals {
    let photoCount: Int
    let years: [Int]
    let pending: Int
    let mapped: Int
    let countries: Int
    let provinces: Int
    let cities: Int

    init(_ visits: [Visit]) {
        photoCount = Set(visits.flatMap(\.photos).map { photo in
            photo.assetID.map(Photo.asset) ?? photo
        }).count
        years = Set(visits.compactMap(\.year)).sorted(by: >)
        pending = visits.filter { $0.point == nil }.count
        mapped = visits.count - pending
        let regions = visits.compactMap(\.region)
        countries = Set(regions.map(\.country).filter { !$0.isEmpty }).count
        provinces = Set(regions.filter { !$0.province.isEmpty }.map { [$0.country, $0.province] }).count
        cities = Set(regions.filter { !$0.city.isEmpty }).count
    }
}
