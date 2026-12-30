import Foundation
import ImageIO

@main
enum MetadataChecks {
    static func main() throws {
        let url = URL(fileURLWithPath: "OldTime/Demo/west.jpg")
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fatalError("Missing fixture") }
        let bytes = NSMutableData()
        let writer = CGImageDestinationCreateWithData(bytes, "public.jpeg" as CFString, 1, nil)!
        let tags: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2023:01:01 03:01:02",
                kCGImagePropertyExifOffsetTimeOriginal: "+08:00"
            ],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 32.5, kCGImagePropertyGPSLatitudeRef: "S",
                kCGImagePropertyGPSLongitude: 63.125, kCGImagePropertyGPSLongitudeRef: "W"
            ] as [CFString: Any]
        ]
        CGImageDestinationAddImage(writer, image, tags as CFDictionary)
        precondition(CGImageDestinationFinalize(writer))
        let metadata = PhotoMetadata(data: bytes as Data)
        precondition(metadata.date == ISO8601DateFormatter().date(from: "2022-12-31T19:01:02Z"))
        precondition(metadata.point == Point(lat: -32.5, lon: -63.125))
        let missing = PhotoMetadata(data: Data())
        precondition(missing.date == nil && missing.point == nil)
        print("PASS: EXIF time zones, southern and western coordinates, missing metadata")
    }
}
