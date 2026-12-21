import Foundation

package struct Bookmark: Identifiable, Equatable, Codable, Sendable {
    package var id: UUID
    package var title: String
    package var url: URL
    package var target: Target?

    package init(id: UUID = UUID(), title: String, url: URL, target: Target? = nil) {
        self.id = id
        self.title = title
        self.url = url
        self.target = target
    }

    package static func address(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.contains(where: { $0.isNewline }),
              let url = URL(string: text), !url.isFileURL, url.user == nil, url.password == nil,
              OpenRequest(url)?.host != nil else { return nil }
        return url
    }
}

package struct BookmarkFolder: Identifiable, Equatable, Codable, Sendable {
    package var id: UUID
    package var title: String
    package var children: [BookmarkItem]

    package init(id: UUID = UUID(), title: String, children: [BookmarkItem] = []) {
        self.id = id
        self.title = title
        self.children = children
    }
}

package enum BookmarkItem: Identifiable, Equatable, Codable, Sendable {
    case link(Bookmark)
    case folder(BookmarkFolder)

    package var id: UUID {
        switch self {
        case .link(let item): item.id
        case .folder(let item): item.id
        }
    }
    package var title: String {
        switch self {
        case .link(let item): item.title
        case .folder(let item): item.title
        }
    }
    package var bookmark: Bookmark? {
        if case .link(let link) = self { return link }
        return nil
    }
    package var children: [BookmarkItem]? {
        if case .folder(let folder) = self { return folder.children }
        return nil
    }

    package func matches(_ text: String) -> Bool {
        if title.localizedStandardContains(text) { return true }
        guard let address = bookmark?.url.absoluteString else { return false }
        return address.localizedStandardContains(text)
            || address.removingPercentEncoding?.localizedStandardContains(text) == true
    }
}

package struct BookmarkLibrary: Codable, Equatable, Sendable {
    package enum Failure: Error, Equatable {
        case invalidAddress, missingTitle, invalidFolder, duplicateFolder, duplicateLink, missingItem, invalidFile
    }

    package var items: [BookmarkItem] = []
    package init() {}

    private func path(to id: UUID) -> [Int]? {
        func find(_ list: [BookmarkItem]) -> [Int]? {
            for (i, item) in list.enumerated() {
                if item.id == id { return [i] }
                if let children = item.children, let rest = find(children) { return [i] + rest }
            }
            return nil
        }
        return find(items)
    }

    package func item(_ id: UUID) -> BookmarkItem? {
        guard let path = path(to: id) else { return nil }
        return at(path)
    }

    private func at(_ path: [Int]) -> BookmarkItem? {
        var current: BookmarkItem?
        for index in path { current = (current?.children ?? items)[index] }
        return current
    }

    package func parent(of id: UUID) -> UUID? {
        guard var path = path(to: id) else { return nil }
        path.removeLast()
        return at(path)?.id
    }

    package func ancestors(of id: UUID) -> [UUID] {
        guard let path = path(to: id) else { return [] }
        return path.indices.compactMap { at(Array(path.prefix($0)))?.id }
    }

    package func folders(excluding id: UUID? = nil) -> [(id: UUID, path: String)] {
        var result: [(UUID, String)] = []
        func visit(_ list: [BookmarkItem], prefix: String) {
            for case .folder(let folder) in list where folder.id != id {
                let title = prefix + folder.title
                result.append((folder.id, title))
                visit(folder.children, prefix: title + " / ")
            }
        }
        visit(items, prefix: "")
        return result
    }

    package func matching(_ query: String) -> [BookmarkItem] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return items }
        func filter(_ list: [BookmarkItem]) -> [BookmarkItem] {
            list.compactMap { item in
                if item.matches(text) { return item }
                guard case .folder(var folder) = item else { return nil }
                folder.children = filter(folder.children)
                return folder.children.isEmpty ? nil : .folder(folder)
            }
        }
        return filter(items)
    }

    private static func edit(_ list: inout [BookmarkItem], at path: ArraySlice<Int>,
                             _ body: (inout [BookmarkItem]) -> Void) {
        guard let index = path.first else { body(&list); return }
        guard case .folder(var folder) = list[index] else { return }
        edit(&folder.children, at: path.dropFirst(), body)
        list[index] = .folder(folder)
    }

    package mutating func remove(_ id: UUID) throws {
        guard let path = path(to: id), let index = path.last else { throw Failure.missingItem }
        Self.edit(&items, at: path.dropLast()) { $0.remove(at: index) }
    }

    /// Index is measured before removing the source, as in NSOutlineView's drop proposal.
    package mutating func save(_ item: BookmarkItem, in parent: UUID?, at index: Int? = nil) throws {
        guard !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.missingTitle }
        let original = path(to: item.id)
        let destination: [Int]
        if let parent {
            guard let location = path(to: parent), at(location)?.children != nil,
                  original.map({ !location.starts(with: $0) }) ?? true else { throw Failure.invalidFolder }
            destination = location
        } else {
            destination = []
        }
        let siblings = at(destination)?.children ?? items
        switch item {
        case .link(let link):
            guard Bookmark.address(link.url.absoluteString) != nil else { throw Failure.invalidAddress }
            guard !siblings.contains(where: { $0.id != link.id && $0.bookmark?.url == link.url })
                else { throw Failure.duplicateLink }
        case .folder(let folder):
            guard !siblings.contains(where: {
                $0.id != folder.id && $0.children != nil && $0.title == folder.title
            }) else { throw Failure.duplicateFolder }
        }
        var offset = index ?? siblings.count
        if let original, let oldIndex = original.last {
            if original.dropLast().elementsEqual(destination) {
                if index == nil { offset = oldIndex }
                else if oldIndex < offset { offset -= 1 }
            }
            try remove(item.id)
        }
        // Removing an earlier sibling may change the destination's index path.
        let updated = parent.flatMap { path(to: $0) } ?? []
        Self.edit(&items, at: updated[...]) { list in
            list.insert(item, at: max(0, min(offset, list.count)))
        }
    }

    package mutating func remember(_ target: Target, for id: UUID, url: URL) throws {
        guard case .link(var link) = item(id), link.url == url else { throw Failure.missingItem }
        link.target = target
        try save(.link(link), in: parent(of: id))
    }

    package func validate() throws {
        var ids = Set<UUID>()
        func check(_ list: [BookmarkItem]) throws {
            for item in list {
                guard ids.insert(item.id).inserted, !item.title.isEmpty else { throw Failure.invalidFile }
                if let link = item.bookmark, Bookmark.address(link.url.absoluteString) == nil { throw Failure.invalidFile }
                if let children = item.children { try check(children) }
            }
        }
        try check(items)
    }
}

package struct BookmarkStore: Sendable {
    package let url: URL
    package init(url: URL) { self.url = url }

    package func load() throws -> BookmarkLibrary {
        do {
            let library = try JSONDecoder().decode(BookmarkLibrary.self, from: Data(contentsOf: url))
            try library.validate()
            return library
        } catch CocoaError.fileReadNoSuchFile {
            return BookmarkLibrary()
        }
    }

    package func save(_ library: BookmarkLibrary) throws {
        let data = try JSONEncoder().encode(library)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
