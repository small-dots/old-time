import Photos

@main
struct PhotoIssueChecks {
    static func main() {
        func error(_ code: PHPhotosError.Code) -> PhotoIssue {
            .failure([PHImageErrorKey: NSError(domain: PHPhotosErrorDomain, code: code.rawValue)])
        }
        precondition(error(.accessUserDenied) == .permission)
        precondition(error(.accessRestricted) == .permission)
        precondition(error(.networkAccessRequired) == .cloud)
        precondition(error(.networkError) == .cloud)
        precondition(PhotoIssue.failure([PHImageResultIsInCloudKey: NSNumber(value: true)]) == .cloud)
        precondition(PhotoIssue.failure([PHImageErrorKey: URLError(.notConnectedToInternet) as NSError]) == .cloud)
        precondition(PhotoIssue.failure(nil) == .unreadable)
        precondition(PhotoIssue.failure([PHImageResultIsInCloudKey: false]) == .unreadable)
        print("PASS: iCloud, offline, authorization and unknown image failures")
    }
}
