import Photos
import UIKit

extension Images {
    enum GalleryEvent {
        case downloading(Double)
        case ready(UIImage)
        case failed(PhotoIssue)
    }

    // Only the visible, full-screen page can initiate a network request.
    static func fullScreen(_ photo: Photo) async -> AsyncStream<GalleryEvent> {
        let (events, result) = AsyncStream<GalleryEvent>.makeStream(bufferingPolicy: .bufferingNewest(1))
        guard case .asset(let id) = photo else {
            let image = await load(photo, pixels: 3000)
            result.yield(image.map(GalleryEvent.ready) ?? .failed(.local))
            result.finish()
            return events
        }
        guard Album.permitted else {
            result.yield(.failed(.permission))
            result.finish()
            return events
        }
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
              !asset.isHidden else {
            let limited = PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited
            result.yield(.failed(limited ? .limited : .missing))
            result.finish()
            return events
        }
        guard !Task.isCancelled else { result.finish(); return events }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        options.progressHandler = { fraction, _, _, _ in
            result.yield(.downloading(fraction))
        }
        let manager = PHImageManager.default()
        let request = manager.requestImage(for: asset, targetSize: CGSize(width: 3000, height: 3000),
                                           contentMode: .aspectFit, options: options) { image, info in
            if let image { result.yield(.ready(image)) }
            else { result.yield(.failed(.failure(info))) }
            result.finish()
        }
        result.onTermination = { reason in
            if case .cancelled = reason { manager.cancelImageRequest(request) }
        }
        return events
    }
}
