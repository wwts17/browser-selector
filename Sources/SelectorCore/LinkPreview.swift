import Foundation

/// Display information only. Forwarding always uses the original OpenRequest.
package struct LinkPreview: Equatable, Sendable {
    package let title: String
    package let detail: String?
    package let address: String

    package init(_ link: OpenRequest, bookmarkTitle: String? = nil) {
        let url = link.url
        if url.isFileURL {
            title = url.lastPathComponent
            detail = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
            address = url.path
            return
        }

        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        parts?.user = nil
        parts?.password = nil
        // URL.host may omit the brackets around an IPv6 literal.
        let host = parts?.host ?? url.host ?? link.host ?? ""
        let destination = host + (url.port.map { ":\($0)" } ?? "")
        address = parts?.string ?? destination
        let name = bookmarkTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !name.isEmpty, name != destination {
            title = name
            detail = destination
        } else {
            title = destination
            let path = url.path(percentEncoded: false)
            detail = path.isEmpty || path == "/" ? nil : path
        }
    }
}
