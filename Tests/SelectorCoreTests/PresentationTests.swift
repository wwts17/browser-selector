import Foundation
import SelectorCore
import Testing

@Test func appearanceKeepsOlderSettingsAndUnknownValuesReadable() throws {
    let legacy = #"{"language":"en","rules":[],"manualProfiles":[],"previousHandlers":{"https":"browser"}}"#
    let decoder = JSONDecoder()
    let old = try decoder.decode(Configuration.self, from: Data(legacy.utf8))
    #expect(old.appearance == nil)
    for appearance in AppAppearance.allCases {
        var settings = old
        settings.appearance = appearance
        let encoded = try JSONEncoder().encode(settings)
        #expect(try decoder.decode(Configuration.self, from: encoded) == settings)
    }
    let unknown = legacy.replacingOccurrences(of: #""language""#, with: #""appearance":"future","language""#)
    let restored = try decoder.decode(Configuration.self, from: Data(unknown.utf8))
    #expect(restored.appearance == .system)
    #expect(restored.previousHandlers == old.previousHandlers)
    #expect(restored.language == "en")
}

@Test func previewSeparatesDestinationFromOriginalURL() throws {
    let url = URL(string: "https://user:password@example.com:9443/a%20page?q=one%26two#anchor")!
    let request = try #require(OpenRequest(url))
    let preview = LinkPreview(request)
    #expect(preview.title == "example.com:9443")
    #expect(preview.detail == "/a page")
    #expect(preview.address == "https://example.com:9443/a%20page?q=one%26two#anchor")
    #expect(request.url == url)
    let bookmark = LinkPreview(request, bookmarkTitle: "My dashboard")
    #expect(bookmark.title == "My dashboard")
    #expect(bookmark.detail == "example.com:9443")
    #expect(bookmark.address == preview.address)
}

@Test func previewOmitsEmptyAndRepeatedDetails() throws {
    let root = try #require(OpenRequest(URL(string: "https://example.com/?q=private#section")!))
    #expect(LinkPreview(root).detail == nil)
    #expect(LinkPreview(root, bookmarkTitle: "example.com") == LinkPreview(root))
    #expect(LinkPreview(root, bookmarkTitle: "  ") == LinkPreview(root))
    let local = try #require(OpenRequest(URL(fileURLWithPath: "/tmp/Report #2.html")))
    #expect(LinkPreview(local).title == "Report #2.html")
    #expect(LinkPreview(local).detail == "/tmp")
    #expect(LinkPreview(local).address == "/tmp/Report #2.html")
    let loopback = try #require(OpenRequest(URL(string: "http://[::1]:8080/")!))
    #expect(LinkPreview(loopback).title == "[::1]:8080")
}
