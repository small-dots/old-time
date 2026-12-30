import CryptoKit
import Foundation

struct Backup: Sendable {
    enum Failure: LocalizedError {
        case damaged, unavailable, busy
        var errorDescription: String? {
            switch self {
            case .damaged: "文件损坏或版本不受支持，未导入任何记录。"
            case .unavailable: "独立保存的照片缺失，无法创建完整备份。"
            case .busy: "正在处理其他记录，请稍后重试。"
            }
        }
    }

    struct Staged: Sendable, Identifiable {
        let id = UUID()
        let entries: [Visit]
        let skipped: Int
        let folder: URL
        func cleanUp() { try? FileManager.default.removeItem(at: folder) }
    }

    private static let magic = Data("OLDTIME1".utf8)
    private static let maxHeader = 64 * 1024 * 1024
    private static let chunk = 1024 * 1024

    // Version 1 stores a length-prefixed manifest and one length-prefixed
    // image per unique file in first-use order. A SHA-256 trailer covers both.
    static func export(_ entries: [Visit], root: URL, to url: URL) throws {
        let names = try validate(entries)
        let header = try JSONEncoder().encode(entries)
        guard header.count <= maxHeader else { throw Failure.unavailable }
        try Data().write(to: url, options: [.withoutOverwriting, .completeFileProtection])
        var finished = false
        defer { if !finished { try? FileManager.default.removeItem(at: url) } }
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        var hash = SHA256()
        func append(_ bytes: Data) throws {
            hash.update(data: bytes)
            try file.write(contentsOf: bytes)
        }
        func size(_ n: UInt64) throws { try append(withUnsafeBytes(of: n.bigEndian) { Data($0) }) }
        try append(magic)
        try size(UInt64(header.count))
        try append(header)
        for name in names {
            let source = try FileHandle(forReadingFrom: root.appending(path: name))
            defer { try? source.close() }
            var remaining = try source.seekToEnd()
            guard remaining > 0 else { throw Failure.unavailable }
            try source.seek(toOffset: 0)
            try size(remaining)
            while remaining > 0 {
                try Task.checkCancellation()
                guard let part = try source.read(upToCount: Int(min(remaining, UInt64(chunk)))),
                      !part.isEmpty else { throw Failure.unavailable }
                try append(part)
                remaining -= UInt64(part.count)
            }
        }
        try file.write(contentsOf: Data(hash.finalize()))
        try file.close()
        finished = true
    }

    static func stage(_ url: URL, existing: Set<String>) throws -> Staged {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var finished = false
        defer { if !finished { try? FileManager.default.removeItem(at: folder) } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        func take(_ n: Int) throws -> Data {
            var data = Data()
            while data.count < n {
                guard let part = try file.read(upToCount: min(chunk, n - data.count)),
                      !part.isEmpty else { throw Failure.damaged }
                data.append(part)
            }
            hash.update(data: data)
            return data
        }
        func size() throws -> UInt64 {
            try take(8).withUnsafeBytes { $0.loadUnaligned(as: UInt64.self).bigEndian }
        }
        guard try take(magic.count) == magic else { throw Failure.damaged }
        let length = try size()
        guard length > 0, length <= UInt64(maxHeader),
              let manifest = try? JSONDecoder().decode([Visit].self, from: take(Int(length))) else {
            throw Failure.damaged
        }
        let names = try validate(manifest)
        var entries = manifest.filter { !existing.contains($0.id) }
        var rename: [String: String] = [:]
        for i in entries.indices {
            entries[i].photos = entries[i].photos.map { photo in
                guard case let .file(name, original) = photo else { return photo }
                let fresh = rename[name] ?? UUID().uuidString
                rename[name] = fresh
                return .file(fresh, originalID: original)
            }
        }
        for name in names {
            var remaining = try size()
            guard remaining > 0 else { throw Failure.damaged }
            var output: FileHandle?
            if let newName = rename[name] {
                let target = folder.appending(path: newName)
                try Data().write(to: target, options: [.withoutOverwriting, .completeFileProtection])
                output = try FileHandle(forWritingTo: target)
            }
            defer { try? output?.close() }
            while remaining > 0 {
                try Task.checkCancellation()
                let part = try take(Int(min(remaining, UInt64(chunk))))
                try output?.write(contentsOf: part)
                remaining -= UInt64(part.count)
            }
        }
        guard try file.read(upToCount: 32) == Data(hash.finalize()),
              try file.read(upToCount: 1)?.isEmpty != false else { throw Failure.damaged }
        finished = true
        return Staged(entries: entries, skipped: manifest.count - entries.count, folder: folder)
    }

    private static func validate(_ entries: [Visit]) throws -> [String] {
        var ids = Set<String>(), seen = Set<String>(), names: [String] = []
        for entry in entries {
            guard ids.insert(entry.id).inserted, !entry.id.isEmpty, !entry.photos.isEmpty else {
                throw Failure.damaged
            }
            if let p = entry.point, !((-90...90).contains(p.lat) && (-180...180).contains(p.lon)) {
                throw Failure.damaged
            }
            if let date = entry.date, !(Date.distantPast...Date.distantFuture).contains(date) {
                throw Failure.damaged
            }
            for photo in entry.photos {
                switch photo {
                case .example: throw Failure.damaged
                case .asset(let id):
                    guard !id.isEmpty else { throw Failure.damaged }
                case .file(let name, _):
                    guard UUID(uuidString: name)?.uuidString == name else { throw Failure.damaged }
                    if seen.insert(name).inserted { names.append(name) }
                }
            }
            if entry.id.hasPrefix("scan-") {
                guard entry.photos.contains(where: { $0.assetID.map { "scan-" + $0 } == entry.id }) else {
                    throw Failure.damaged
                }
            } else if UUID(uuidString: entry.id) == nil { throw Failure.damaged }
        }
        return names
    }
}
