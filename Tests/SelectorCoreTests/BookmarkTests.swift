import Foundation
import SelectorCore
import Testing

private let home = URL(string: "https://example.com/work?team=A&v=3#today")!
private let work = Target(browserID: Chromium.chrome.id, profile: "Profile 2", isPrivate: true)
private let other = Target(browserID: "com.apple.Safari")
private let export = """
<!DOCTYPE NETSCAPE-Bookmark-file-1>
<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">
<TITLE>Bookmarks</TITLE><H1>Bookmarks</H1>
<DL><p>
    <DT><H3 ADD_DATE="11" PERSONAL_TOOLBAR_FOLDER="true">Work &amp; Development</H3>
    <DL><p>
        <DT><A HREF="https://example.com/work?team=A&amp;v=3#today" ADD_DATE="1">Hello World</A>
        <DT><A HREF="https://example.com/work?team=A&amp;v=3#today">duplicate</A>
        <DT><H3 FOLDED>References</H3>
        <DL><p>
            <DT><A href="https://swift.example/">Swift</A>
            <DD>Notes
            <DT><A href="https://apple.example">Apple</A>
        </DL><p>
        <DT><A href="https://end.example/">End</A>
    </DL><p>
    <DT><A href="https://example.com/work?team=A&amp;v=3#today">Root</A>
    <DT><A href="javascript:alert(1)">No</A>
    <DT><A href="file:///tmp/home.html">File</A>
    <DT><A href="mailto:reader@example.org">Mail</A>
</DL><p>
"""

@Test func importFoldersAndDuplicates() throws {
    let first = try BookmarkImport(data: Data(export.utf8), into: BookmarkLibrary())
    #expect(first.added == 5)
    #expect(first.duplicates == 1)
    #expect(first.skipped == 3)
    var library = first.library
    #expect(library.items.map(\.title) == ["Work & Development", "Root"])
    let children = try #require(library.items.first?.children)
    #expect(children.map(\.title) == ["Hello World", "References", "End"])
    #expect(children.first?.bookmark?.url == home)
    #expect(children[1].children?.map(\.title) == ["Swift", "Apple"])
    #expect(library.matching("SWIFT.example").first?.children?.first?.children?.map(\.title) == ["Swift"])
    #expect(library.matching("Work").first?.children == children)
    try library.remember(work, for: children[0].id, url: home)
    let second = try BookmarkImport(data: Data(export.utf8), into: library)
    #expect(second.added == 0)
    #expect(second.duplicates == 6)
    #expect(second.library == library)
    #expect(throws: (any Error).self) {
        try BookmarkImport(data: Data("<html>Not a bookmark file</html>".utf8), into: library)
    }
}

@Test func editMoveSortAndDelete() throws {
    var library = BookmarkLibrary()
    let folder = BookmarkFolder(title: "Work")
    let ref = BookmarkFolder(title: "References")
    var item = Bookmark(title: "Local", url: home)
    try library.save(.link(item), in: nil)
    try library.save(.folder(folder), in: nil)
    try library.save(.folder(ref), in: folder.id)
    try library.save(.link(item), in: ref.id)
    #expect(library.ancestors(of: item.id) == [folder.id, ref.id])
    let before = library
    #expect(throws: BookmarkLibrary.Failure.invalidFolder) {
        try library.save(.folder(folder), in: ref.id)
    }
    #expect(throws: BookmarkLibrary.Failure.duplicateLink) {
        try library.save(.link(Bookmark(title: "Same", url: home)), in: ref.id)
    }
    #expect(library == before)
    item.title = "Updated"
    try library.save(.link(item), in: folder.id, at: 0)
    #expect(library.items.first?.children?.map(\.title) == ["Updated", "References"])
    try library.save(.link(item), in: folder.id, at: 2)
    #expect(library.items.first?.children?.map(\.title) == ["References", "Updated"])
    try library.remove(folder.id)
    #expect(library.items.isEmpty)
}

@Test func persistAndValidateBookmarks() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = BookmarkStore(url: root.appending(path: "bookmarks.json"))
    var library = try file.load()
    let item = Bookmark(title: "A", url: home, target: work)
    try library.save(.link(item), in: nil)
    try file.save(library)
    #expect(try file.load() == library)
    try Data("bad".utf8).write(to: file.url)
    #expect(throws: DecodingError.self) { try file.load() }
    #expect(try Data(contentsOf: file.url) == Data("bad".utf8))
    for input in ["", "https://", "javascript:void(0)", "data:text/html,x", "file:///tmp/a.htm",
                  "https://name:secret@example.com", "chrome://version", "http://example.com invalid/"] {
        #expect(Bookmark.address(input) == nil)
    }
    #expect(Bookmark.address(" https://example.com/guide ") != nil)
}

@Test func bookmarkRoutingIsIndependent() throws {
    var config = Configuration()
    config.remember(host: "example.com", target: other)
    var queue = LinkQueue()
    let link = OpenRequest(home)!
    let prompt = Bookmark(title: "One", url: home)
    let fixed = Bookmark(title: "Two", url: home, target: work)
    queue.add(prompt, ask: false)
    queue.add(fixed, ask: false)
    queue.add(fixed, ask: true)
    queue.add([link])
    #expect(queue.next(config) == .show(link))
    #expect(queue.bookmarkID == prompt.id)
    #expect(queue.bookmarkTitle == "One")
    queue.finish()
    #expect(queue.next(config) == .open(link, work))
    #expect(queue.failed() == link)
    #expect(queue.bookmarkID == fixed.id)
    #expect(queue.bookmarkTitle == "Two")
    queue.finish()
    #expect(queue.next(config) == .show(link))
    queue.finish()
    #expect(queue.next(config) == .open(link, other))
    #expect(queue.bookmarkID == nil)
    #expect(queue.bookmarkTitle == nil)
}

@Test func languageCompatibleWithExistingSettings() throws {
    let old = Data(#"{"rules":[],"manualProfiles":[],"previousHandlers":{"https":"browser"}}"#.utf8)
    var settings = try JSONDecoder().decode(Configuration.self, from: old)
    #expect(settings.language == nil)
    settings.language = "en"
    let saved = try JSONDecoder().decode(Configuration.self, from: JSONEncoder().encode(settings))
    #expect(saved.previousHandlers["https"] == "browser")
    #expect(saved.language == "en")
}

@Test func preserveTitlesWithoutCharsetAndMatchEncodedURLs() throws {
    struct Sample: Decodable {
        let folder, title, term, path, file, profile: String
    }
    let url = try #require(Bundle.module.url(forResource: "zh-Hans", withExtension: "json", subdirectory: "i18n"))
    let sample = try JSONDecoder().decode(Sample.self, from: Data(contentsOf: url))
    let html = """
    <!DOCTYPE NETSCAPE-Bookmark-file-1>
    <DL><DT><H3>\(sample.folder)</H3><DL>
    <DT><A HREF="https://example.com/%E8%B5%84%E6%96%99">\(sample.title)</A>
    </DL></DL>
    """
    let result = try BookmarkImport(data: Data(html.utf8), into: BookmarkLibrary())
    #expect(result.library.items.first?.title == sample.folder)
    let link = try #require(result.library.items.first?.children?.first)
    #expect(link.title == sample.title)
    #expect(link.matches(sample.path))
    #expect(link.matches(sample.term))
    #expect(!link.matches(sample.folder))
    #expect(Bookmark.address("https://example.com/\(sample.path)") != nil)
    let file = URL(fileURLWithPath: "/tmp").appendingPathComponent(sample.file)
    let request = try #require(OpenRequest(file))
    #expect(LinkPreview(request).title == sample.file)
    let state = #"{"profile":{"info_cache":{"Default":{"name":"\#(sample.profile)"}}}}"#
    let profiles = try Chromium.chrome.profiles(from: Data(state.utf8))
    #expect(profiles.first?.name == sample.profile)
}

@Test func moveToLaterSiblingAndKeepBookmarkSettings() throws {
    let parent = BookmarkFolder(title: "Book")
    let child = BookmarkFolder(title: "Child")
    let bookmark = Bookmark(title: "Page", url: home, target: work)
    var library = BookmarkLibrary()
    try library.save(.folder(parent), in: nil)
    try library.save(.link(bookmark), in: parent.id)
    try library.save(.folder(child), in: parent.id)
    try library.save(.link(bookmark), in: child.id)
    #expect(library.item(child.id)?.children == [.link(bookmark)])
    #expect(library.parent(of: bookmark.id) == child.id)
    #expect(throws: BookmarkLibrary.Failure.missingItem) {
        try library.remember(other, for: bookmark.id, url: URL(string: "https://elsewhere.example")!)
    }
    #expect(library.item(bookmark.id)?.bookmark?.target == work)
}
