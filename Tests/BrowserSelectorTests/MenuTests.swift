import AppKit
import Testing
@testable import BrowserSelector

@MainActor @Test func dockOffersOnlyLibraryActions() throws {
    let delegate = AppDelegate()
    let menu = try #require(delegate.applicationDockMenu(.shared))
    let actions = menu.items.filter { !$0.isSeparatorItem }
    #expect(actions.map(\.title) == [tr("Show Bookmarks"), tr("Search Bookmarks"),
                                    tr("Add Bookmark…"), tr("Settings…")])
    #expect(actions.compactMap { $0.representedObject as? MenuCommand } ==
        [.page(.bookmarks), .search, .addBookmark, .page(.general)])
    for item in actions {
        let action = try #require(item.action)
        #expect(item.target === delegate)
        #expect(delegate.responds(to: action))
        #expect(item.keyEquivalent.isEmpty)
    }
}

@MainActor @Test func menuBarRoutesToTheSameCommandsAsDock() throws {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    let previousBar = app.mainMenu
    let previousWindowMenu = app.windowsMenu
    let previousHelpMenu = app.helpMenu
    defer {
        app.mainMenu = previousBar
        app.windowsMenu = previousWindowMenu
        app.helpMenu = previousHelpMenu
    }
    delegate.installMenu()
    let bar = try #require(app.mainMenu)
    let actions = bar.items.compactMap(\.submenu).flatMap(\.items)
    func command(_ key: String) -> MenuCommand? {
        actions.first { $0.keyEquivalent == key && $0.keyEquivalentModifierMask == .command }?
            .representedObject as? MenuCommand
    }
    #expect(command(",") == .page(.general))
    #expect(command("n") == .addBookmark)
    #expect(command("f") == .search)
    #expect(command("w") == .close)
    #expect(command("e") == .edit)
    let returns = actions.filter { $0.keyEquivalent == "\r" }
    #expect(returns.count == 3)
    for (action, modifiers) in [(MenuCommand.open, NSEvent.ModifierFlags()), (.openWith, .option), (.rename, .shift)] {
        let item = try #require(returns.first { $0.representedObject as? MenuCommand == action })
        #expect(item.keyEquivalentModifierMask == modifiers)
    }
    for page in SettingsPage.allCases {
        #expect(command(String(page.rawValue + 1)) == .page(page))
    }
    let dock = try #require(delegate.applicationDockMenu(app))
    let mainCommands = actions.compactMap { $0.representedObject as? MenuCommand }
    for case let command as MenuCommand in dock.items.compactMap(\.representedObject) {
        #expect(mainCommands.contains(command))
    }
}
