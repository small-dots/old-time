import Foundation

@main
enum BackupChecks {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID().uuidString
        let payload = Data(repeating: 17, count: 3_000_555)
        try payload.write(to: root.appending(path: id))
        let pic = Photo.file(id, originalID: "local")
        let a = Visit(date: Date(), point: Point(lat: 20, lon: 102), photos: [pic, .asset("123")],
                      title: "故事", note: "一张照片", favorite: true)
        let b = Visit(date: nil, point: nil, photos: [pic])
        let out = root.appending(path: "test.otbackup")
        try Backup.export([a,b], root: root, to: out)
        let result = try Backup.stage(out, existing: [b.id])
        defer { result.cleanUp() }
        precondition(result.entries.count == 1 && result.skipped == 1)
        guard let item = result.entries.first, case let .file(newName, original) = item.photos.first else { fatalError() }
        precondition(item.id == a.id && newName != id && original == "local")
        let copy = try Data(contentsOf: result.folder.appending(path: newName))
        precondition(copy == payload)
        precondition(item.title == a.title && item.note == a.note && item.favorite && item.photos[1] == .asset("123"))
        let repeated = try Backup.stage(out, existing: [a.id, b.id])
        defer { repeated.cleanUp() }
        precondition(repeated.entries.isEmpty && repeated.skipped == 2)
        let raw = try Data(contentsOf: out)
        var flipped = raw
        flipped[flipped.count - 35] ^= 1
        for bad in [Data(), raw.prefix(30), raw.dropLast(), flipped, raw + Data([0])] {
            let invalid = root.appending(path: "bad")
            try bad.write(to: invalid)
            do {
                let unexpected = try Backup.stage(invalid, existing: [])
                unexpected.cleanUp()
                fatalError("Invalid backup accepted")
            } catch Backup.Failure.damaged {}
        }
        var invalid = b
        invalid.photos = [.file("../file", originalID: nil)]
        do {
            try Backup.export([invalid], root: root, to: root.appending(path: "other"))
            fatalError("Unsafe path accepted")
        } catch Backup.Failure.damaged {}
        print("PASS: multi-chunk backup, files and references, merging, invalid path, corruption and truncation")
    }
}
