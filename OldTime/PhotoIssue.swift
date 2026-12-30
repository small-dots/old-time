import Photos

enum PhotoIssue: String, Error {
    case permission = "未获相册访问权限，请在设置中允许访问。"
    case limited = "当前仅允许访问部分照片，请确认这张照片仍在授权范围内。"
    case missing = "相册中找不到这张照片，请确认它未被删除或隐藏。"
    case cloud = "未能从 iCloud 加载高清照片，请检查网络后重试。"
    case local = "无法读取本机照片文件。"
    case unreadable = "高清照片加载失败，请稍后重试。"

    static func failure(_ info: [AnyHashable: Any]?) -> PhotoIssue {
        if let error = info?[PHImageErrorKey] as? NSError {
            if error.domain == PHPhotosErrorDomain {
                switch PHPhotosError.Code(rawValue: error.code) {
                case .accessUserDenied, .accessRestricted: return .permission
                case .networkAccessRequired, .networkError: return .cloud
                default: break
                }
            }
            if error.domain == NSURLErrorDomain { return .cloud }
        }
        if info?[PHImageResultIsInCloudKey] as? Bool == true { return .cloud }
        return .unreadable
    }
}
