import Foundation

@main
enum DomainChecks {
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = Date(timeIntervalSince1970: 1_704_067_200)
        let lake = Point(lat: 30.25, lon: 120.15)
        let pier = Point(lat: 30.251, lon: 120.15)
        let other = Point(lat: 30.252, lon: 120.15)
        func shot(_ id: String, _ seconds: Double, _ whereAt: Point?) -> Shot {
            Shot(id: id, date: date.addingTimeInterval(seconds), point: whereAt)
        }
        let album = [
            shot("a", 0, lake), shot("a", 0, lake), shot("b", 45, pier),
            shot("c", 90, other), shot("d", 16_200, other),
            shot("e", 86_399, other), shot("f", 86_400, other),
            shot("g", 90_000, nil), Shot(id: "h", date: nil, point: nil)
        ]
        let groups = Timeline.build(album, edits: [], calendar: calendar)
        precondition(groups.count == 7)
        precondition(groups[5].photos == [.asset("a"), .asset("b")])
        precondition(groups.last?.date == nil)
        precondition(groups == Timeline.build(album.reversed(), edits: [], calendar: calendar))
        let stats = Totals(groups)
        precondition(stats.pending == 2 && stats.mapped == 5 && stats.photoCount == 8)
        var edit = groups[5]
        edit.note = "妈妈拍的照片"
        edit.favorite = true
        edit.point = pier
        let after = Timeline.build(album + [shot("i", 1, lake)], edits: [edit], calendar: calendar)
        precondition(Totals(after).photoCount == 9)
        precondition(Timeline.filtered(after, year: nil, query: "妈妈") == [edit])
        precondition(Timeline.filtered(after, year: 1900).isEmpty)
        let anniversary = calendar.date(byAdding: .year, value: 1, to: date)!
        let newer = Visit(date: anniversary, point: lake, photos: [.asset("new")])
        let pair = [newer, edit]
        precondition(Timeline.anniversaries(pair, today: anniversary, calendar: calendar) == [edit])
        precondition(Timeline.mapped(pair, through: newer.year, cumulative: false) == [newer])
        precondition(Timeline.mapped(pair, through: newer.year, cumulative: true) == pair)
        precondition(Timeline.mapped(pair, through: edit.year, cumulative: true) == [edit])
        precondition(Timeline.build([], edits: [edit]) == [edit])
        let manual = Visit(date: date, point: lake, photos: [.file("copy", originalID: "a")])
        precondition(Totals(Timeline.build(album, edits: [manual])).photoCount == 8)
        edit.region = RegionName(country: "中国", province: "浙江省", city: "杭州市")
        let totals = Totals([manual, edit])
        precondition(totals.photoCount == 2 && totals.cities == 1 && totals.countries == 1)
        precondition(Timeline.filtered([manual, edit], year: nil, query: "杭州") == [edit])
        let encoded = try JSONEncoder().encode([manual, edit])
        let decoded = try JSONDecoder().decode([Visit].self, from: encoded)
        precondition(decoded == [manual, edit])
        precondition(Point(lat: 0, lon: -179.9999).meters(to: Point(lat: 0, lon: 179.9999)) < 23)
        let many = (0..<50_000).map { shot("id\($0)", Double($0), lake) }
        precondition(Timeline.build(many, edits: [], calendar: calendar).first?.photos.count == many.count)
        print("PASS: grouping, duplicate IDs, dates, locations, totals, filters, edits, serialization, 50k photos")
    }
}
