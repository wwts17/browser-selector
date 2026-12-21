import AppKit
import SwiftUI
import SelectorCore

struct BookmarkOutline: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let outline = LibraryOutline(model: model)
        outline.frame = scroll.bounds
        scroll.documentView = outline
        model.bookmarks.outline = outline
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let outline = scroll.documentView as? LibraryOutline
        outline?.display(revision: model.bookmarks.revision, query: model.bookmarks.query,
                         language: AppLanguage.shared.code, browsers: model.browsers.map(\.id))
    }
}

private final class Node {
    let item: BookmarkItem
    let children: [Node]
    init(_ item: BookmarkItem) {
        self.item = item
        children = (item.children ?? []).map(Node.init)
    }
}

@MainActor
private final class ActionItem: NSMenuItem {
    let performAction: () -> Void
    init(_ title: String, symbol: String, command: MenuCommand? = nil, key: String = "", action: @escaping () -> Void) {
        performAction = action
        super.init(title: title, action: #selector(run), keyEquivalent: command?.shortcut?.key ?? key)
        if let shortcut = command?.shortcut { keyEquivalentModifierMask = shortcut.modifiers }
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func run() { performAction() }
}

@MainActor
final class LibraryOutline: NSOutlineView, NSOutlineViewDelegate, NSOutlineViewDataSource {
    private let model: AppModel
    private var library: BookmarkModel { model.bookmarks }
    private var roots: [Node] = []
    private var revision = -1
    private var query = ""
    private var language = ""
    private var browsers: [String] = []
    private var reloading = false

    init(model: AppModel) {
        self.model = model
        super.init(frame: .zero)
        let column = NSTableColumn(identifier: .init("bookmarks"))
        addTableColumn(column)
        outlineTableColumn = column
        column.resizingMask = .autoresizingMask
        columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        autoresizingMask = [.width, .height]
        style = .fullWidth
        focusRingType = .none
        headerView = nil
        backgroundColor = .clear
        rowHeight = 44
        intercellSpacing = NSSize(width: 0, height: 2)
        indentationPerLevel = 17
        allowsMultipleSelection = false
        allowsEmptySelection = true
        allowsColumnReordering = false
        allowsColumnResizing = false
        delegate = self
        dataSource = self
        setAccessibilityLabel(tr("Bookmarks"))
    }

    required init?(coder: NSCoder) { fatalError() }

    func display(revision: Int, query: String, language: String, browsers: [String]) {
        guard revision != self.revision || query != self.query || language != self.language ||
              browsers != self.browsers else { return }
        let searching = query != self.query && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        self.revision = revision
        self.query = query
        self.language = language
        self.browsers = browsers
        reloading = true
        defer { reloading = false }
        let activeID = library.selected
        let reveal = library.reveal
        roots = library.library.matching(query).map(Node.init)
        setAccessibilityLabel(tr("Bookmarks"))
        reloadData()
        func restore(_ nodes: [Node]) {
            for node in nodes where node.item.children != nil {
                if !query.isEmpty || library.expanded.contains(node.item.id) {
                    expandItem(node)
                    restore(node.children)
                }
            }
        }
        restore(roots)
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let restoreRow = (0..<numberOfRows).first { index in
            guard let node = item(atRow: index) as? Node else { return false }
            return searching ? node.item.matches(term) : node.item.id == activeID
        }
        if let index = restoreRow ?? (numberOfRows > 0 ? 0 : nil) {
            selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            if reveal != nil || !query.isEmpty { scrollRowToVisible(index) }
        } else { deselectAll(nil) }
        // Do not publish a selection change from within SwiftUI's update pass.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.syncSelection()
            if self.library.reveal == reveal { self.library.reveal = nil }
        }
    }

    func focusList() {
        window?.makeFirstResponder(self)
        if selectedRow < 0, numberOfRows > 0 {
            selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        if selectedRow >= 0 { scrollRowToVisible(selectedRow) }
    }

    @objc func copy(_ sender: Any?) { library.copyAddress() }

    func toggleSelectedFolder() {
        guard let node = item(atRow: selectedRow) as? Node, node.item.children != nil else { return }
        if isItemExpanded(node) { collapseItem(node) } else { expandItem(node) }
    }

    private func syncSelection() {
        let id = (item(atRow: selectedRow) as? Node)?.item.id
        if library.selected != id { library.selected = id }
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        if !reloading { syncSelection() }
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard !reloading, query.isEmpty, let node = notification.userInfo?["NSObject"] as? Node else { return }
        library.expanded.insert(node.item.id)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard !reloading, query.isEmpty, let node = notification.userInfo?["NSObject"] as? Node else { return }
        library.expanded.remove(node.item.id)
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? Node)?.children.count ?? roots.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        ((item as? Node)?.children ?? roots)[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? Node)?.item.children != nil
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor column: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? Node else { return nil }
        let id = NSUserInterfaceItemIdentifier("LibraryCell")
        let cell = makeView(withIdentifier: id, owner: self) as? LibraryCell ?? LibraryCell()
        cell.identifier = id
        cell.show(node.item, model: model)
        cell.activate = { [weak self, weak node] sender in
            guard let self, let node else { return }
            let row = self.row(forItem: node)
            guard row >= 0 else { return }
            self.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            self.focusList()
            if let sender {
                self.actions(for: node.item).popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
            } else { self.library.open() }
        }
        return cell
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        guard let node = item(atRow: row) as? Node else { return nil }
        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        focusList()
        return actions(for: node.item)
    }

    private func actions(for item: BookmarkItem) -> NSMenu {
        let menu = NSMenu()
        let store = library
        if item.bookmark != nil {
            menu.addItem(ActionItem(tr("Open"), symbol: "arrow.up.right", command: .open) { store.open() })
            menu.addItem(ActionItem(tr("Open With…"), symbol: "macwindow.on.rectangle", command: .openWith) { store.open(ask: true) })
            menu.addItem(ActionItem(tr("Copy URL"), symbol: "link", key: "c") { store.copyAddress() })
            menu.addItem(.separator())
            menu.addItem(ActionItem(tr("Edit…"), symbol: "pencil", command: .edit) { store.edit(.edit) })
        } else {
            menu.addItem(ActionItem(tr("Add Bookmark"), symbol: "bookmark", command: .addBookmark) {
                store.editing = BookmarkDraft(parent: item.id)
            })
            menu.addItem(ActionItem(tr("New Folder"), symbol: "folder.badge.plus", command: .newFolder) {
                store.editing = BookmarkDraft(folder: true, parent: item.id)
            })
            menu.addItem(.separator())
        }
        menu.addItem(ActionItem(tr("Rename…"), symbol: "character.cursor.ibeam", command: .rename) { store.edit(.rename) })
        menu.addItem(ActionItem(tr("Move…"), symbol: "folder") { store.edit(.move) })
        menu.addItem(.separator())
        menu.addItem(ActionItem(tr("Delete…"), symbol: "trash", command: .delete) { store.removing = item })
        return menu
    }

    private struct Destination {
        var parent: UUID?
        var index: Int?
        var frame: NSRect
    }

    // Restrict drags to this tree. The insertion marker and folder highlight use
    // the very same pre-removal indices that BookmarkLibrary.save accepts.
    private func destination(at point: NSPoint, source: Node) -> Destination? {
        guard visibleRect.contains(point) else { return nil }
        let row = row(at: point)
        guard row >= 0, let node = item(atRow: row) as? Node else {
            let edge = rect(ofRow: numberOfRows - 1).maxY
            return Destination(index: roots.count, frame: NSRect(x: 6, y: edge - 1, width: bounds.width - 12, height: 2))
        }
        var ancestor: Node? = node
        while let current = ancestor {
            if current === source { return nil }
            ancestor = parent(forItem: current) as? Node
        }
        let rect = rect(ofRow: row)
        let x = frameOfCell(atColumn: 0, row: row).minX
        if node.item.children != nil, abs(rect.midY - point.y) < rect.height * 0.30 {
            return Destination(parent: node.item.id, frame: rect.insetBy(dx: 2, dy: 1))
        }
        let below = point.y >= rect.midY
        let line = NSRect(x: x, y: (below ? rect.maxY : rect.minY) - 1,
                          width: max(2, rect.width - x - 6), height: 2)
        if below, isItemExpanded(node), !node.children.isEmpty {
            return Destination(parent: node.item.id, index: 0, frame: line)
        }
        let parent = parent(forItem: node) as? Node
        let siblings = parent?.children ?? roots
        guard let index = siblings.firstIndex(where: { $0 === node }) else { return nil }
        return Destination(parent: parent?.item.id, index: index + (below ? 1 : 0), frame: line)
    }

    override func mouseDown(with event: NSEvent) {
        let start = convert(event.locationInWindow, from: nil)
        let row = row(at: start)
        guard let window, row >= 0, query.isEmpty, event.clickCount == 1,
              !event.modifierFlags.contains(.control), let source = item(atRow: row) as? Node,
              start.x >= frameOfCell(atColumn: 0, row: row).minX else {
            super.mouseDown(with: event)
            return
        }
        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        focusList()
        var dragging = false
        let indicator = NSView()
        indicator.wantsLayer = true
        defer { indicator.removeFromSuperview() }
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown],
                                         until: .distantFuture, inMode: .eventTracking, dequeue: true) {
            if next.type == .keyDown {
                if next.keyCode == 53 { return }
                continue
            }
            let point = convert(next.locationInWindow, from: nil)
            if next.type == .leftMouseUp {
                if dragging, let drop = destination(at: point, source: source) {
                    _ = library.move(source.item.id, to: drop.parent, at: drop.index)
                }
                return
            }
            if !dragging {
                guard hypot(point.x - start.x, point.y - start.y) >= 4 else { continue }
                dragging = true
                addSubview(indicator)
            }
            autoscroll(with: next)
            guard let drop = destination(at: point, source: source) else {
                indicator.isHidden = true
                continue
            }
            indicator.isHidden = false
            indicator.frame = drop.frame
            let folder = drop.index == nil
            let color = NSColor.controlAccentColor
            indicator.layer?.backgroundColor = color.withAlphaComponent(folder ? 0.12 : 1).cgColor
            indicator.layer?.borderColor = color.cgColor
            indicator.layer?.borderWidth = folder ? 1.5 : 0
            indicator.layer?.cornerRadius = folder ? 6 : 1
        }
    }
}

private final class LibraryCell: NSTableCellView {
    private let badge = NSImageView()
    private let titleButton = NSButton()
    private let domain = NSTextField(labelWithString: "")
    private let browser = NSImageView()
    private let more = NSButton()
    var activate: ((NSButton?) -> Void)?

    init() {
        super.init(frame: .zero)
        for view in [badge, titleButton, domain, browser, more] as [NSView] { addSubview(view) }
        titleButton.isBordered = false
        titleButton.alignment = .left
        titleButton.font = .systemFont(ofSize: 13, weight: .medium)
        titleButton.lineBreakMode = .byTruncatingTail
        titleButton.target = self
        titleButton.action = #selector(open)
        titleButton.refusesFirstResponder = true
        domain.font = .systemFont(ofSize: 12)
        domain.lineBreakMode = .byTruncatingMiddle
        domain.textColor = .secondaryLabelColor
        more.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: nil)
        more.imagePosition = .imageOnly
        more.bezelStyle = .regularSquare
        more.isBordered = false
        more.refusesFirstResponder = true
        more.target = self
        more.action = #selector(menuAction)
        browser.imageScaling = .scaleProportionallyUpOrDown
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ item: BookmarkItem, model: AppModel) {
        titleButton.title = item.title
        titleButton.toolTip = item.bookmark.map { $0.title + "\n" + $0.url.absoluteString } ?? item.title
        more.toolTip = tr("More")
        more.setAccessibilityLabel(tr("More"))
        let link = item.bookmark
        badge.image = NSImage(systemSymbolName: link == nil ? "folder.fill" : "bookmark.fill",
                              accessibilityDescription: nil)
        badge.symbolConfiguration = .init(pointSize: link == nil ? 16 : 14, weight: .regular)
        domain.stringValue = link?.url.host(percentEncoded: false) ?? ""
        domain.toolTip = link?.url.absoluteString
        browser.isHidden = link == nil
        if let target = link?.target {
            let app = model.browser(target.browserID)
            browser.image = app?.icon ?? NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
            browser.toolTip = [app?.name ?? tr("Browser unavailable"), model.profileLabel(target),
                               target.isPrivate ? tr("Private") : nil].compactMap { $0 }.joined(separator: " · ")
        } else {
            browser.image = NSImage(systemSymbolName: "safari", accessibilityDescription: nil)
            browser.toolTip = tr("Ask Every Time")
        }
        browser.setAccessibilityLabel(browser.toolTip ?? "")
        updateTint()
        needsLayout = true
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { updateTint() }
    }

    private func updateTint() {
        let selected = backgroundStyle == .emphasized
        badge.contentTintColor = selected ? .white : domain.stringValue.isEmpty ? .systemBlue : .secondaryLabelColor
        domain.textColor = selected ? .white.withAlphaComponent(0.85) : .secondaryLabelColor
        titleButton.contentTintColor = selected ? .white : .labelColor
        more.contentTintColor = selected ? .white : .secondaryLabelColor
        browser.contentTintColor = browser.image?.isTemplate == true ? more.contentTintColor : nil
    }

    override func layout() {
        super.layout()
        // An outline column may extend beyond its clip view after a window resize.
        let viewport = enclosingScrollView?.contentView
        let w = min(bounds.width, viewport.map { convert($0.bounds, from: $0).maxX } ?? bounds.width)
        let mid = bounds.midY
        badge.frame = NSRect(x: 2, y: mid - 11, width: 22, height: 22)
        more.frame = NSRect(x: w - 36, y: mid - 13, width: 30, height: 26)
        browser.frame = NSRect(x: w - 72, y: mid - 10, width: 20, height: 20)
        let domainWidth = w < 310 ? 0 : min(240, (viewport?.bounds.width ?? w) * 0.34)
        domain.frame = NSRect(x: w - 88 - domainWidth, y: mid - 8, width: domainWidth, height: 17)
        let maxWidth = max(0, w - 130 - (browser.isHidden ? 0 : domainWidth))
        titleButton.frame = NSRect(x: 32, y: mid - 13, width: min(maxWidth, titleButton.intrinsicContentSize.width + 5), height: 26)
    }

    @objc private func open() { activate?(nil) }
    @objc private func menuAction() { activate?(more) }
}
