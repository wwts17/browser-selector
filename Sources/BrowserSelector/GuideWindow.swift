import SwiftUI

@MainActor
final class GuideWindow: NSWindow {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 456),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        title = tr("Browser Selector Help")
        isReleasedWhenClosed = false
        contentMinSize = NSSize(width: 460, height: 330)
        center()
    }

    func show(shortcuts: Bool) {
        contentView = NSHostingView(rootView: GuideView(shortcuts: shortcuts))
        if isMiniaturized { deminiaturize(nil) }
        makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

private struct GuideView: View {
    @ViewState var shortcuts: Bool

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $shortcuts) {
                Text(tr("User Guide")).tag(false)
                Text(tr("Keyboard Shortcuts")).tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 294).padding(.vertical, 16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if shortcuts { keys } else { guide }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }.id(shortcuts)
        }
        .environment(\.locale, Locale(identifier: AppLanguage.shared.code))
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 20) {
            section("bookmark", tr("Open a Bookmark"),
                    tr("Click a title to open it. Choose a browser in the bookmark editor or select Ask Every Time. Use Open With from the shortcut menu for a different browser."))
            section("folder", tr("Organize Bookmarks"),
                    tr("Import an HTML bookmarks file from the File menu. Drag rows to reorder or move them into folders. Use the row menu to edit or rename an item."))
            section("arrow.triangle.branch", tr("Web Links"),
                    tr("In Settings, test a link before setting Browser Selector as the default. Website rules apply to incoming links. Bookmarks have their own browser choices."))
            section("macwindow", tr("Window and Dock"),
                    tr("Close the window and click the Dock icon to return. Right-click the icon to search or add a bookmark. When launched only for a link, the chooser exits after the last request."))
        }
    }

    private func section(_ icon: String, _ title: String, _ details: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(.blue).frame(width: 22)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(details).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var keys: some View {
        keyGroup(tr("Window"), [
            (tr("Switch Pages"), "⌘1 – ⌘4"),
            (tr("Move Focus"), "Tab / ⇧Tab"),
            (tr("Settings"), "⌘,"),
            (tr("Minimize"), "⌘M"),
            (tr("Hide Browser Selector"), "⌘H"),
            (tr("Close Window"), "⌘W"),
            (tr("Quit Browser Selector"), "⌘Q")
        ])
        keyGroup(tr("Bookmarks"), [
            (tr("Search Bookmarks"), "⌘F"),
            (tr("Select a Bookmark"), "↑ ↓"),
            (tr("Collapse or Expand a Folder"), "← →"),
            (tr("Open"), "↩"),
            (tr("Open With…"), "⌥↩"),
            (tr("Add Bookmark"), "⌘N"),
            (tr("New Folder"), "⇧⌘N"),
            (tr("Import Bookmarks"), "⇧⌘O"),
            (tr("Edit"), "⌘E"),
            (tr("Rename"), "⇧↩ / F2"),
            (tr("Copy URL"), "⌘C"),
            (tr("Delete…"), "⌘⌫")
        ])
        keyGroup(tr("Choose Browser"), [
            (tr("Select and Open"), "← ↑ ↓ →  ↩"),
            (tr("Open by Position"), "1 – 9"),
            (tr("Bookmark Current Link…"), "⌘D"),
            (tr("Cancel"), "Esc")
        ])
    }

    private func keyGroup(_ title: String, _ entries: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            Divider()
            ForEach(entries.indices, id: \.self) { i in
                HStack {
                    Text(entries[i].0)
                    Spacer()
                    Text(verbatim: entries[i].1).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }
    }
}
