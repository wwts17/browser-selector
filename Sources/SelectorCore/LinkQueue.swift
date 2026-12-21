import Foundation

/// Only the first request can be displayed or in flight. Keep it until a
/// confirmed handoff or explicit cancellation, even when more URLs arrive.
package struct LinkQueue {
    package enum Step: Equatable {
        case idle
        case show(OpenRequest)
        case open(OpenRequest, Target)
        case busy
    }

    private struct Entry {
        let link: OpenRequest
        var bookmarkID: UUID?
        var bookmarkTitle: String?
        var target: Target?
    }

    private var requests: [Entry] = []
    private var inFlight = false
    private var choosing = false

    package init() {}
    package var count: Int { requests.count }

    package var bookmarkID: UUID? { requests.first?.bookmarkID }
    package var bookmarkTitle: String? { requests.first?.bookmarkTitle }

    package mutating func add(_ links: [OpenRequest]) {
        requests.append(contentsOf: links.map { Entry(link: $0) })
    }

    package mutating func add(_ bookmark: Bookmark, ask: Bool) {
        guard let link = OpenRequest(bookmark.url), !bookmark.url.isFileURL else { return }
        requests.append(Entry(link: link, bookmarkID: bookmark.id, bookmarkTitle: bookmark.title,
                              target: ask ? nil : bookmark.target))
    }

    package mutating func next(_ config: Configuration) -> Step {
        guard !inFlight && !choosing else { return .busy }
        guard let current = requests.first else { return .idle }
        let target = current.bookmarkID == nil ? config.match(current.link) : current.target
        if let target {
            inFlight = true
            return .open(current.link, target)
        }
        choosing = true
        return .show(current.link)
    }

    package mutating func choose() -> Bool {
        guard choosing else { return false }
        choosing = false
        inFlight = true
        return true
    }

    package mutating func failed() -> OpenRequest? {
        guard inFlight else { return nil }
        inFlight = false
        choosing = true
        return requests.first?.link
    }

    package mutating func finish() {
        guard inFlight || choosing else { return }
        requests.removeFirst()
        inFlight = false
        choosing = false
    }
}
