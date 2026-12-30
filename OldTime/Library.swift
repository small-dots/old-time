import Photos
import SwiftData
import SwiftUI
import ImageIO
import MapKit

extension Point {
    init(_ coordinate: CLLocationCoordinate2D) {
        lat = coordinate.latitude
        lon = coordinate.longitude
    }
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

@Model
final class JournalEntry {
    @Attribute(.unique) var key: String
    var payload: Data

    init(_ visit: Visit) throws {
        key = visit.id
        payload = try JSONEncoder().encode(visit)
    }
}

enum Files {
    static let root = URL.applicationSupportDirectory.appending(path: "OldTime", directoryHint: .isDirectory)
    static let index = root.appending(path: "album.json")

    static func write(_ bytes: Data, to path: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try bytes.write(to: path, options: [.atomic, .completeFileProtection])
    }
}

enum Album {
    static var permitted: Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return status == .authorized || status == .limited
    }

    static func read(all: Bool, progress: @escaping @Sendable (Int, Int) -> Void) throws -> [Shot] {
        guard permitted else { return [] }
        let result: PHFetchResult<PHAsset>
        if all {
            let options = PHFetchOptions()
            options.includeHiddenAssets = false
            result = PHAsset.fetchAssets(with: .image, options: options)
        } else {
            guard FileManager.default.fileExists(atPath: Files.index.path) else { return [] }
            let ids = try JSONDecoder().decode([String].self, from: Data(contentsOf: Files.index))
            result = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        }
        var shots = [Shot]()
        shots.reserveCapacity(result.count)
        for i in 0..<result.count {
            if i.isMultiple(of: 250) { progress(i, result.count) }
            autoreleasepool {
                let asset = result.object(at: i)
                guard !asset.isHidden else { return }
                shots.append(Shot(id: asset.localIdentifier, date: asset.creationDate,
                                  point: asset.location.map { Point($0.coordinate) }))
            }
        }
        if all {
            try Files.write(JSONEncoder().encode(shots.map(\.id)), to: Files.index)
        }
        return shots
    }
}

@MainActor @Observable
final class Journal {
    var visits = [Visit]()
    var demo = false
    var ready = false
    var busy = false
    var progress: (Int, Int)?
    var error: String?
    var limited = false
    var denied = false
    var revision = UUID()
    private var shots = [Shot]()
    private var entries = [Visit]()
    private var context: ModelContext?
    private var container: ModelContainer?

    var savedStories: [Visit] { entries }

    func restore(_ backup: Backup.Staged) async throws -> Int {
        guard let context, !demo, !busy else { throw Backup.Failure.busy }
        busy = true
        defer { busy = false }
        let ids = Set(entries.map(\.id))
        let records = backup.entries.filter { !ids.contains($0.id) }
        var moved: [URL] = []
        do {
            try FileManager.default.createDirectory(at: Files.root, withIntermediateDirectories: true)
            var copied = Set<String>()
            for entry in records {
                for case .file(let name, _) in entry.photos where copied.insert(name).inserted {
                    let dest = Files.root.appending(path: name)
                    try FileManager.default.moveItem(at: backup.folder.appending(path: name), to: dest)
                    moved.append(dest)
                }
                context.insert(try JournalEntry(entry))
            }
            try context.save()
        } catch {
            context.rollback()
            for file in moved { try? FileManager.default.removeItem(at: file) }
            throw error
        }
        entries.append(contentsOf: records)
        await rebuild()
        return records.count
    }

    func start() async {
        guard context == nil else { return }
        do {
            let config = ModelConfiguration(cloudKitDatabase: .none)
            let db = try ModelContainer(for: JournalEntry.self, configurations: config)
            container = db
            let context = ModelContext(db)
            entries = try context.fetch(FetchDescriptor<JournalEntry>()).map {
                try JSONDecoder().decode(Visit.self, from: $0.payload)
            }
            self.context = context
            guard UserDefaults.standard.bool(forKey: "didOpen") || !entries.isEmpty else { return }
            await scan(all: false)
        } catch { self.error = "无法打开本地记录。\(error.localizedDescription)" }
    }

    func showDemo() {
        demo = true
        visits = Visit.examples
        revision = UUID()
        ready = true
    }

    func scan(all: Bool) async {
        guard !busy, context != nil else { return }
        busy = true
        defer { progress = nil; busy = false }
        if all { _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite) }
        limited = PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited
        denied = !Album.permitted && PHPhotoLibrary.authorizationStatus(for: .readWrite) != .notDetermined
        do {
            let photos = try await Task.detached(priority: .userInitiated) {
                try Album.read(all: all) { [weak self] n, total in
                    Task { @MainActor in
                        if self?.busy == true { self?.progress = (n, total) }
                    }
                }
            }.value
            shots = photos
            demo = false
            await rebuild()
            UserDefaults.standard.set(true, forKey: "didOpen")
            ready = true
        } catch { self.error = "整理失败。\(error.localizedDescription)" }
    }

    private func rebuild() async {
        let source = shots, saved = entries
        let groups = await Task.detached(priority: .userInitiated) {
            Timeline.build(source, edits: saved)
        }.value
        visits = groups
        revision = UUID()
    }

    @discardableResult
    func save(_ visit: Visit) async -> Bool {
        if demo {
            if let idx = visits.firstIndex(where: { $0.id == visit.id }) { visits[idx] = visit }
            else { visits.insert(visit, at: 0) }
            revision = UUID()
            return true
        }
        guard let context, !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            let key = visit.id
            let query = FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.key == key })
            if let record = try context.fetch(query).first {
                record.payload = try JSONEncoder().encode(visit)
            } else {
                context.insert(try JournalEntry(visit))
            }
            try context.save()
            entries.removeAll { $0.id == key }
            entries.append(visit)
            await rebuild()
            return true
        } catch {
            context.rollback()
            self.error = "保存失败。\(error.localizedDescription)"
            return false
        }
    }
}

enum Images {
    static func thumbnail(_ photo: Photo, pixels: CGFloat) -> UIImage? {
        switch photo {
        case .example(let name): return UIImage(named: name + ".jpg")
        case .file(let name, _):
            let url = Files.root.appending(path: name)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceThumbnailMaxPixelSize: pixels
                  ] as CFDictionary) else { return nil }
            return UIImage(cgImage: image)
        case .asset(let id):
            guard Album.permitted,
                  let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
                  !asset.isHidden else { return nil }
            let options = PHImageRequestOptions()
            options.isSynchronous = true
            options.isNetworkAccessAllowed = false
            options.resizeMode = .fast
            options.deliveryMode = .highQualityFormat
            var output: UIImage?
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: pixels, height: pixels),
                                                  contentMode: .aspectFit, options: options) { output = $0; _ = $1 }
            return output
        }
    }

    // Synchronous PhotoKit decoding stays on a bounded queue, including during rapid map pans.
    private static let queue: OperationQueue = {
        let work = OperationQueue()
        work.qualityOfService = .userInitiated
        work.maxConcurrentOperationCount = 4
        return work
    }()

    static func load(_ photo: Photo, pixels: CGFloat) async -> UIImage? {
        let cancellation = Progress(totalUnitCount: 1)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.addOperation {
                    let image = cancellation.isCancelled ? nil : thumbnail(photo, pixels: pixels)
                    continuation.resume(returning: image)
                }
            }
        } onCancel: { cancellation.cancel() }
    }
}

struct Picture: View {
    let photo: Photo
    var pixels: CGFloat = 900
    @State private var image: UIImage?
    @State private var done = false

    var body: some View {
        Color(uiColor: .secondarySystemFill).overlay {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else if done { Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary) }
            else { ProgressView() }
        }.clipped().task(id: photo) {
            done = false
            image = nil
            let value = await Images.load(photo, pixels: pixels)
            guard !Task.isCancelled else { return }
            image = value
            done = true
        }
    }
}
