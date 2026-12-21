import Foundation

package struct BookmarkImport: Sendable {
    package private(set) var added = 0
    package private(set) var duplicates = 0
    package private(set) var skipped = 0
    package private(set) var library: BookmarkLibrary

    package init(data: Data, into existing: BookmarkLibrary) throws {
        library = existing
        // HTML exported by browsers commonly omits closing DT, DD and P tags.
        let options: XMLNode.Options = [.documentTidyHTML, .nodeLoadExternalEntitiesNever]
        let document: XMLDocument
        // A Data-only parse can discard CJK text when the export lacks a charset.
        if let html = String(data: data, encoding: .utf8) {
            document = try XMLDocument(xmlString: html, options: options)
        } else {
            document = try XMLDocument(data: data, options: options)
        }
        guard let body = document.rootElement()?.elements(forName: "body").first,
              let root = Self.firstList(body) else { throw BookmarkLibrary.Failure.invalidFile }
        var items = existing.items
        try merge(root, into: &items, depth: 0)
        library.items = items
    }

    private static func firstList(_ root: XMLElement) -> XMLElement? {
        if root.localName == "dl" { return root }
        for case let child as XMLElement in root.children ?? [] {
            if let list = firstList(child) { return list }
        }
        return nil
    }

    // Tidy groups headings and nested lists in different wrappers across export formats.
    // Stop at each DL so bookmarks never leak into the parent folder.
    private static func entries(_ root: XMLElement, visit: (XMLElement) throws -> Void) rethrows {
        for case let child as XMLElement in root.children ?? [] {
            switch child.localName {
            case "a", "h3", "dl": try visit(child)
            case "script", "style": continue
            default: try entries(child, visit: visit)
            }
        }
    }

    private mutating func merge(_ root: XMLElement, into items: inout [BookmarkItem], depth: Int) throws {
        guard depth <= 100 else { throw BookmarkLibrary.Failure.invalidFile }
        var urls = Set(items.compactMap { $0.bookmark?.url })
        var folders: [String: Int] = [:]
        for (i, item) in items.enumerated() where item.children != nil { folders[item.title] = i }
        var heading: String?
        try Self.entries(root) { node in
            switch node.localName {
            case "h3":
                heading = node.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
            case "dl":
                let title = heading.flatMap { $0.isEmpty ? nil : $0 } ?? "–"
                heading = nil
                if let index = folders[title], case .folder(var folder) = items[index] {
                    try merge(node, into: &folder.children, depth: depth + 1)
                    items[index] = .folder(folder)
                } else {
                    var folder = BookmarkFolder(title: title)
                    try merge(node, into: &folder.children, depth: depth + 1)
                    folders[title] = items.count
                    items.append(.folder(folder))
                }
            case "a":
                heading = nil
                guard let href = node.attribute(forName: "href")?.stringValue, let url = Bookmark.address(href) else {
                    skipped += 1
                    return
                }
                guard urls.insert(url).inserted else { duplicates += 1; return }
                let title = node.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                items.append(.link(Bookmark(title: title.isEmpty ? (url.host ?? href) : title, url: url)))
                added += 1
            default: break
            }
        }
    }
}
