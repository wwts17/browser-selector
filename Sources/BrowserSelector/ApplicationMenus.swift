import AppKit

enum MenuCommand: Equatable {
    case showMain, page(SettingsPage), search, addBookmark, newFolder, importBookmarks, saveLink
    case open, openWith, edit, rename, move, delete
    case close, showPicker, guide, shortcuts

    /// The main menu and the outline's shortcut menu share these bindings.
    var shortcut: (key: String, modifiers: NSEvent.ModifierFlags)? {
        switch self {
        case .addBookmark: ("n", .command)
        case .newFolder: ("n", [.command, .shift])
        case .open: ("\r", [])
        case .openWith: ("\r", .option)
        case .edit: ("e", .command)
        case .rename: ("\r", .shift)
        case .delete: ("\u{08}", .command)
        default: nil
        }
    }
}

extension AppDelegate: NSMenuItemValidation {
    func installMenu() {
        let bar = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let menu = NSMenu(title: title)
            bar.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
            return menu
        }

        let app = submenu("Browser Selector")
        app.addItem(withTitle: tr("About Browser Selector"),
                    action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        add(.page(.general), to: app, tr("Settings…"), ",")
        app.addItem(.separator())
        app.addItem(withTitle: tr("Hide Browser Selector"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: tr("Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)),
                    keyEquivalent: "h").keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: tr("Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: tr("Quit Browser Selector"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = submenu(tr("File"))
        add(.addBookmark, to: file, tr("Add Bookmark…"))
        add(.newFolder, to: file, tr("New Folder…"))
        add(.importBookmarks, to: file, tr("Import Bookmarks…"), "o", [.command, .shift])
        add(.saveLink, to: file, tr("Bookmark Current Link…"), "d")
        file.addItem(.separator())
        add(.close, to: file, tr("Close Window"), "w")

        let edit = submenu(tr("Edit"))
        edit.addItem(withTitle: tr("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: tr("Redo"), action: Selector(("redo:")), keyEquivalent: "z")
            .keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: tr("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: tr("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: tr("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: tr("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        add(.search, to: edit, tr("Search Bookmarks"), "f")

        let bookmarks = submenu(tr("Bookmarks"))
        add(.open, to: bookmarks, tr("Open"))
        add(.openWith, to: bookmarks, tr("Open With…"))
        bookmarks.addItem(.separator())
        add(.edit, to: bookmarks, tr("Edit…"))
        add(.rename, to: bookmarks, tr("Rename…"))
        add(.move, to: bookmarks, tr("Move…"))
        bookmarks.addItem(.separator())
        add(.delete, to: bookmarks, tr("Delete…"))

        let view = submenu(tr("View"))
        for page in SettingsPage.allCases {
            add(.page(page), to: view, page.title, String(page.rawValue + 1))
        }

        let window = submenu(tr("Window"))
        window.addItem(withTitle: tr("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: tr("Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        add(.showMain, to: window, tr("Show Main Window"))
        add(.showPicker, to: window, tr("Choose Browser"))

        let help = submenu(tr("Help"))
        add(.guide, to: help, tr("User Guide"))
        add(.shortcuts, to: help, tr("Keyboard Shortcuts"))

        NSApp.mainMenu = bar
        NSApp.windowsMenu = window
        NSApp.helpMenu = help
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        add(.page(.bookmarks), to: menu, tr("Show Bookmarks"))
        add(.search, to: menu, tr("Search Bookmarks"))
        add(.addBookmark, to: menu, tr("Add Bookmark…"), "")
        menu.addItem(.separator())
        add(.page(.general), to: menu, tr("Settings…"))
        return menu
    }

    private func add(_ command: MenuCommand, to menu: NSMenu, _ title: String, _ key: String? = nil,
                     _ modifiers: NSEvent.ModifierFlags = .command) {
        let shortcut = key.map { ($0, modifiers) } ?? command.shortcut
        let item = menu.addItem(withTitle: title, action: #selector(invokeCommand(_:)), keyEquivalent: shortcut?.0 ?? "")
        item.target = self
        item.representedObject = command
        item.keyEquivalentModifierMask = item.keyEquivalent.isEmpty ? [] : shortcut?.1 ?? []
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let command = item.representedObject as? MenuCommand else { return true }
        if case .page(let page) = command, item.keyEquivalent == String(page.rawValue + 1) {
            item.state = page == visiblePage ? .on : .off
        }
        return canPerform(command)
    }

    @objc private func invokeCommand(_ sender: NSMenuItem) {
        guard let command = sender.representedObject as? MenuCommand, canPerform(command) else { return }
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        perform(command)
    }
}
