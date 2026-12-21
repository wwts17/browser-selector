import Foundation
import SelectorCore
import Testing

@Test func manualLaunchStaysOpenBetweenRequests() {
    var session = AppSession()
    #expect(session.mode == .starting)
    #expect(!session.canExitAutomatically(pending: 0))
    session.showMain()
    session.receiveLinks()
    #expect(session.mode == .desktop)
    #expect(!session.canExitAutomatically(pending: 0))
}

@Test func externalLaunchWaitsForAllRequests() {
    var session = AppSession()
    session.receiveLinks()
    var queue = LinkQueue()
    let request = OpenRequest(URL(string: "https://example.com")!)!
    queue.add([request, request])
    #expect(session.mode == .linksOnly)
    #expect(queue.next(Configuration()) == .show(request))
    queue.finish()
    #expect(!session.canExitAutomatically(pending: queue.count))
    #expect(queue.next(Configuration()) == .show(request))
    let choosing = queue.choose()
    #expect(choosing)
    #expect(!session.canExitAutomatically(pending: queue.count))
    queue.finish()
    #expect(session.canExitAutomatically(pending: queue.count))
}

@Test func openingSettingsCancelsPendingExit() {
    var session = AppSession()
    session.receiveLinks()
    #expect(session.canExitAutomatically(pending: 0))
    session.showMain()
    #expect(!session.canExitAutomatically(pending: 0))
    session.receiveLinks()
    #expect(session.mode == .desktop)
    #expect(!session.canExitAutomatically(pending: 0))
}
