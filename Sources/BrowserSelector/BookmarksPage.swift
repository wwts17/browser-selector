import SwiftUI
import SelectorCore

struct BookmarksPage: View {
    let model: AppModel
    @Bindable var store: BookmarkModel

    var body: some View {
        HStack(spacing: 10) {
            PageTitle(page: .bookmarks)
            Spacer(minLength: 4)
            SearchBox(store: store).frame(minWidth: 120, idealWidth: 214, maxWidth: 250).frame(height: 26)
            if store.importing {
                ProgressView().controlSize(.small)
            } else {
                SymbolButton("square.and.arrow.down", label: tr("Import Bookmarks")) { store.chooseImport() }
            }
            SymbolButton("folder.badge.plus", label: tr("New Folder")) {
                store.editing = BookmarkDraft(folder: true, parent: store.destination)
            }
            Button { store.editing = BookmarkDraft(parent: store.destination) } label: {
                Label(tr("Add"), systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .help(tr("Add Bookmark"))
        }.disabled(store.loadingFailed)
            .sheet(item: $store.editing, onDismiss: { store.outline?.focusList() }) { draft in
                BookmarkEditor(model: model, draft: draft)
            }
            .alert(tr("Delete “%@”?", store.removing?.title ?? ""),
                   isPresented: Binding(get: { store.removing != nil }, set: { if !$0 { store.removing = nil } }),
                   presenting: store.removing) { item in
                Button(tr("Cancel"), role: .cancel) {}
                Button(tr("Delete"), role: .destructive) { store.delete(item.id) }
            } message: { item in
                if item.children?.isEmpty == false { Text(tr("All bookmarks and folders inside will also be deleted.")) }
            }
            .alert("Browser Selector", isPresented: Binding(get: { store.message != nil },
                    set: { if !$0 { store.message = nil } })) {
                Button(tr("OK"), role: .cancel) {}
            } message: { Text(store.message ?? "") }
        if store.loadingFailed {
            ContentUnavailableView {
                Label(tr("Could not read the bookmark file."), systemImage: "exclamationmark.triangle")
            } actions: { Button(tr("Retry")) { store.load() } }
        } else {
            BookmarkOutline(model: model)
                .padding(.vertical, 5)
                .padding(.horizontal, 6)
                .overlay {
                    if store.library.items.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "bookmark").font(.system(size: 33, weight: .light))
                                .foregroundStyle(.tertiary)
                            HStack(spacing: 10) {
                                Button(tr("Import Bookmarks")) { store.chooseImport() }
                                Button(tr("Add Bookmark")) { store.editing = BookmarkDraft() }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                    } else if !store.query.isEmpty && store.library.matching(store.query).isEmpty {
                        Text(tr("No Results")).foregroundStyle(.secondary)
                    }
                }
                .settingsCard()
                .onAppear { DispatchQueue.main.async { store.applyFocus() } }
        }
    }
}

private struct SearchBox: NSViewRepresentable {
    let store: BookmarkModel

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.refusesFirstResponder = false
        store.search = field
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        field.placeholderString = tr("Search Bookmarks")
        field.setAccessibilityLabel(tr("Search Bookmarks"))
        if field.stringValue != store.query { field.stringValue = store.query }
    }

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }

    @MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {
        let store: BookmarkModel
        init(store: BookmarkModel) { self.store = store }
        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSSearchField { store.query = field.stringValue }
        }
    }
}

struct BookmarkEditor: View {
    let model: AppModel
    @ViewState var draft: BookmarkDraft
    @ViewState private var error: String?
    @Environment(\.dismiss) private var dismiss

    private var title: String {
        switch draft.mode {
        case .add: draft.isFolder ? tr("New Folder") : tr("Add Bookmark")
        case .edit: draft.isFolder ? tr("Edit Folder") : tr("Edit Bookmark")
        case .move: tr("Move")
        case .rename: tr("Rename")
        }
    }

    private var full: Bool { draft.mode == .edit || draft.mode == .add }
    private var valid: Bool {
        if draft.isFolder || draft.mode == .rename { return !draft.trimmed.isEmpty }
        return draft.validURL != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.title2.bold())
            Grid(alignment: .leading, horizontalSpacing: 15, verticalSpacing: 14) {
                if full && !draft.isFolder {
                    GridRow {
                        Text(tr("URL")).foregroundStyle(.secondary)
                        TextField("https://example.com", text: $draft.address)
                            .autocorrectionDisabled()
                    }
                }
                if draft.mode != .move {
                    GridRow {
                        Text(tr("Name")).foregroundStyle(.secondary)
                        TextField(draft.validURL?.host ?? tr("Name"), text: $draft.name)
                    }
                }
                if draft.mode != .rename {
                    GridRow {
                        Text(tr("Folder")).foregroundStyle(.secondary)
                        Picker(tr("Folder"), selection: $draft.parent) {
                            Text(tr("All Bookmarks")).tag(nil as UUID?)
                            ForEach(model.bookmarks.library.folders(excluding: draft.id), id: \.id) { folder in
                                Text(verbatim: folder.path).tag(Optional(folder.id))
                            }
                        }.labelsHidden()
                    }
                }
                if full && !draft.isFolder {
                    BrowserOptions(model: model, selection: $draft.target, allowAsking: true)
                }
            }
            .textFieldStyle(.roundedBorder)
            if let error {
                Text(error).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            } else if !draft.isFolder && !draft.address.isEmpty && draft.validURL == nil {
                Text(explanation(BookmarkLibrary.Failure.invalidAddress)).font(.callout).foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button(tr("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(draft.mode == .move ? tr("Move") : tr("Save")) {
                    do { try model.bookmarks.save(draft); dismiss() }
                    catch { self.error = explanation(error) }
                }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }
        .padding(24).frame(width: 464)
    }
}

struct BrowserOptions: View {
    let model: AppModel
    @Binding var selection: Target?
    let allowAsking: Bool

    var body: some View {
        GridRow {
            Text(tr("Open With")).foregroundStyle(.secondary)
            Picker(tr("Browser"), selection: Binding(get: { selection?.browserID }, set: { value in
                selection = value.map { Target(browserID: $0) }
            })) {
                if allowAsking { Text(tr("Ask Every Time")).tag(nil as String?) }
                if let id = selection?.browserID, model.browser(id) == nil {
                    Text(tr("Browser unavailable")).tag(Optional(id))
                }
                ForEach(model.browsers) { browser in
                    Text(verbatim: browser.name).tag(Optional(browser.id))
                }
            }.labelsHidden()
        }
        if let value = selection, Chromium(rawValue: value.browserID) != nil {
            let profiles = model.profiles(value.browserID)
            GridRow {
                Text(tr("Profile")).foregroundStyle(.secondary)
                Picker(tr("Profile"), selection: Binding(get: { selection?.profile }, set: { selection?.profile = $0 })) {
                    Text(tr("Default")).tag(nil as String?)
                    if let old = value.profile, !profiles.contains(where: { $0.directory == old }) {
                        Text(tr("%@ (unavailable)", old)).tag(Optional(old))
                    }
                    ForEach(profiles) { item in
                        Text(verbatim: "\(item.name) · \(item.directory)").tag(Optional(item.directory))
                    }
                }.labelsHidden()
            }
            GridRow {
                Color.clear.frame(width: 1, height: 1)
                Toggle(tr("Private Browsing"), isOn: Binding(get: { selection?.isPrivate ?? false },
                                                              set: { selection?.isPrivate = $0 }))
            }
        }
    }
}
