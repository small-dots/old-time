import Foundation
import ImageIO

/// Read only metadata included in the user's selection when PhotoKit access is limited.
struct PhotoMetadata: Sendable {
    var date: Date?
    var point: Point?

    init(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let fields = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return }
        if let exif = fields[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let value = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            let parser = DateFormatter()
            parser.locale = Locale(identifier: "en_US_POSIX")
            let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String ?? ""
            parser.dateFormat = "yyyy:MM:dd HH:mm:ss" + (offset.isEmpty ? "" : "XXXXX")
            date = parser.date(from: value + offset)
        }
        guard let gps = fields[kCGImagePropertyGPSDictionary] as? [CFString: Any],
              let lat = gps[kCGImagePropertyGPSLatitude] as? Double,
              let lon = gps[kCGImagePropertyGPSLongitude] as? Double,
              let north = gps[kCGImagePropertyGPSLatitudeRef] as? String,
              let east = gps[kCGImagePropertyGPSLongitudeRef] as? String,
              ["N", "S"].contains(north), ["E", "W"].contains(east),
              (0...90).contains(lat), (0...180).contains(lon) else { return }
        point = Point(lat: north == "S" ? -lat : lat, lon: east == "W" ? -lon : lon)
    }
}
