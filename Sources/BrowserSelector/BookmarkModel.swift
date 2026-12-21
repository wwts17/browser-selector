import AppKit
import Observation
import SelectorCore
import UniformTypeIdentifiers

struct BookmarkDraft: Identifiable {
    enum Mode { case add, edit, rename, move }
    let id: UUID
    let mode: Mode
    let isFolder: Bool
    var name: String
    var address: String
    var parent: UUID?
    var target: Target?

    init(item: BookmarkItem? = nil, mode: Mode = .add, folder: Bool = false,
         parent: UUID? = nil, url: URL? = nil) {
        id = item?.id ?? UUID()
        self.mode = mode
        isFolder = item?.children != nil || folder
        name = item?.title ?? url?.host ?? ""
        address = (item?.bookmark?.url ?? url)?.absoluteString ?? ""
        self.parent = parent
        target = item?.bookmark?.target
    }

    var validURL: URL? { Bookmark.address(address) }
    var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

@MainActor @Observable
final class BookmarkModel {
    private let file = BookmarkStore(url: URL.applicationSupportDirectory.appending(path: "BrowserSelector/bookmarks.json"))
    private(set) var library = BookmarkLibrary()
    private(set) var revision = 0
    private(set) var loadingFailed = false
    private(set) var importing = false
    private var loaded = false
    var selected: UUID?
    var expanded: Set<UUID> = []
    var reveal: UUID?
    var query = ""
    var editing: BookmarkDraft?
    var removing: BookmarkItem?
    var message: String?
    @ObservationIgnored weak var outline: LibraryOutline?
    @ObservationIgnored weak var search: NSSearchField?
    @ObservationIgnored var focusSearch = false
    @ObservationIgnored var openLink: ((Bookmark, Bool) -> Void)?

    func applyFocus() {
        if focusSearch { search?.selectText(nil) }
        else { outline?.focusList() }
    }

    var current: BookmarkItem? { selected.flatMap { library.item($0) } }
    var destination: UUID? {
        guard let item = current else { return nil }
        return item.children != nil ? item.id : library.parent(of: item.id)
    }

    func load() {
        guard !loaded else { return }
        do {
            library = try file.load()
            loadingFailed = false
            loaded = true
            revision += 1
        } catch {
            loadingFailed = true
        }
    }

    private func update(reveal id: UUID? = nil, _ change: (inout BookmarkLibrary) throws -> Void) throws {
        load()
        guard loaded else { throw BookmarkLibrary.Failure.invalidFile }
        var next = library
        try change(&next)
        try file.save(next)
        library = next
        if let id {
            selected = id
            reveal = id
            query = ""
            expanded.formUnion(library.ancestors(of: id))
        }
        revision += 1
    }

    func save(_ draft: BookmarkDraft) throws {
        let item: BookmarkItem
        if draft.isFolder {
            let previous = library.item(draft.id)?.children ?? []
            item = .folder(BookmarkFolder(id: draft.id, title: draft.trimmed, children: previous))
        } else {
            guard let url = draft.validURL else { throw BookmarkLibrary.Failure.invalidAddress }
            let title = draft.trimmed.isEmpty ? (url.host ?? "") : draft.trimmed
            item = .link(Bookmark(id: draft.id, title: title, url: url, target: draft.target))
        }
        try update(reveal: draft.id) { try $0.save(item, in: draft.parent) }
    }

    func remember(_ target: Target, id: UUID, url: URL) throws {
        try update { try $0.remember(target, for: id, url: url) }
    }

    func move(_ id: UUID, to parent: UUID?, at index: Int?) -> Bool {
        guard let item = library.item(id) else { return false }
        do {
            try update(reveal: id) { try $0.save(item, in: parent, at: index) }
            return true
        } catch {
            message = explanation(error)
            return false
        }
    }

    func delete(_ id: UUID) {
        do {
            let parent = library.parent(of: id)
            try update { try $0.remove(id) }
            selected = parent
            expanded.remove(id)
        } catch { message = explanation(error) }
    }

    func edit(_ mode: BookmarkDraft.Mode) {
        guard let item = current else { return }
        editing = BookmarkDraft(item: item, mode: mode, parent: library.parent(of: item.id))
    }

    func open(ask: Bool = false) {
        guard let item = current else { return }
        if let link = item.bookmark { openLink?(link, ask) }
        else { outline?.toggleSelectedFolder() }
    }

    func copyAddress() {
        guard let url = current?.bookmark?.url else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(url.absoluteString, forType: .string)
    }

    func chooseImport() {
        guard !importing, !loadingFailed else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.html]
        panel.prompt = tr("Import")
        panel.title = tr("Import Bookmarks")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importing = true
        let library = self.library
        let revision = self.revision
        Task {
            defer { importing = false }
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try BookmarkImport(data: Data(contentsOf: url), into: library)
                }.value
                guard self.revision == revision else {
                    message = tr("Bookmarks changed during import. Please import again.")
                    return
                }
                if result.library != library {
                    try update { $0 = result.library }
                    query = ""
                }
                message = tr("Added %lld · Duplicates %lld · Skipped %lld",
                             result.added, result.duplicates, result.skipped)
            } catch {
                message = tr("Import failed. Check the HTML file and try again.")
            }
        }
    }
}
