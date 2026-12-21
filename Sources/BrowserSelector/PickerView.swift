import SwiftUI
import SelectorCore

// The standalone macOS 27 Command Line Tools ship the State wrapper without
// the Xcode-only SwiftUI macro plugin. Resolve the property wrapper explicitly.
typealias ViewState<Value> = SwiftUI.State<Value>

@MainActor @Observable
final class Selection {
    let link: OpenRequest
    let warning: Error?
    var count: Int
    var profiles: [String: String] = [:]
    var isPrivate = false
    var remember = false
    var draft: BookmarkDraft?
    var focus = 0
    let bookmarkID: UUID?
    let preview: LinkPreview
    var waiting: Int { max(0, count - 1) }
    var canBookmark: Bool { bookmarkID == nil && !link.url.isFileURL }

    func addBookmark(_ model: AppModel) {
        guard canBookmark, draft == nil else { return }
        model.bookmarks.load()
        draft = BookmarkDraft(url: link.url)
    }

    func move(_ code: UInt16, browsers: [Browser]) {
        guard !browsers.isEmpty else { return }
        let eligible = browsers.indices.filter { !isPrivate || browsers[$0].chromium != nil }
        guard let position = eligible.firstIndex(of: focus) else { focus = eligible.first ?? 0; return }
        let columns = min(3, browsers.count)
        if code == 125 || code == 126 {
            let next = focus + (code == 125 ? columns : -columns)
            if eligible.contains(next) { focus = next; return }
        }
        let delta = code == 123 || code == 126 ? -1 : 1
        focus = eligible[(position + delta + eligible.count) % eligible.count]
    }

    init(link: OpenRequest, count: Int, warning: Error?, bookmarkID: UUID?, bookmarkTitle: String?) {
        self.bookmarkID = bookmarkID
        self.link = link
        self.count = count
        self.warning = warning
        preview = LinkPreview(link, bookmarkTitle: bookmarkTitle)
    }

    func ensureFocus(in browsers: [Browser]) {
        if browsers.indices.contains(focus), !isPrivate || browsers[focus].chromium != nil { return }
        focus = browsers.firstIndex { !isPrivate || $0.chromium != nil } ?? 0
    }
}

struct PickerView: View {
    let model: AppModel
    @Bindable var selection: Selection
    let choose: (Int) -> Void
    let cancel: () -> Void
    let settings: (SettingsPage) -> Void

    private var columns: Int { max(1, min(3, model.browsers.count)) }
    private var rows: Int { (model.browsers.count + columns - 1) / columns }
    private var accent: Color { selection.isPrivate ? .purple : .accentColor }
    private var hasProfiles: Bool {
        model.browsers.contains { !model.profiles($0.id).isEmpty || selection.profiles[$0.id] != nil }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            header
            if let warning = selection.warning.map({ explanation($0) }) ?? (model.loadFailed ? tr("Could not read settings. Automatic routing is paused.") : nil) {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if model.browsers.isEmpty {
                VStack(spacing: 8) {
                    Text(tr("No browsers found.")).foregroundStyle(.secondary)
                    Button(tr("Refresh")) { model.refresh() }
                }.frame(maxWidth: .infinity, minHeight: 80)
            } else if rows > 2 {
                ScrollViewReader { proxy in
                    ScrollView { grid }.frame(height: hasProfiles ? 208 : 174)
                        .onChange(of: selection.focus) { _, index in proxy.scrollTo(index) }
                }
            } else {
                grid
            }
            footer
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(width: columns == 3 ? 430 : 400)
        .fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial, in: shape)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.93), in: shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.14)))
        .tint(accent)
        .environment(\.locale, Locale(identifier: AppLanguage.shared.code))
        .onChange(of: selection.isPrivate) { selection.ensureFocus(in: model.browsers) }
        .onChange(of: model.browsers.map(\.id)) { selection.ensureFocus(in: model.browsers) }
        .sheet(item: $selection.draft) { draft in BookmarkEditor(model: model, draft: draft) }
    }

    private var header: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: selection.preview.title)
                    .font(.system(size: 15, weight: .semibold))
                if let detail = selection.preview.detail {
                    Text(verbatim: detail).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1).truncationMode(.middle)
            .help(selection.preview.address)
            .padding(.leading, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            if selection.waiting > 0 {
                Text(tr("%lld queued", selection.waiting))
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    .fixedSize().padding(.horizontal, 7).padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
            }
            HStack(spacing: 2) {
                if selection.canBookmark {
                    SymbolButton("bookmark", label: tr("Add Bookmark")) { selection.addBookmark(model) }
                }
                SymbolButton("gearshape", label: tr("Settings")) { settings(.general) }
                SymbolButton("xmark", label: tr("Cancel"), action: cancel)
            }.fixedSize()
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if let name = selection.link.host {
                Toggle(selection.bookmarkID == nil ? tr("Remember This Host") : tr("Remember This Bookmark"),
                       isOn: $selection.remember)
                    .toggleStyle(.checkbox)
                    .help(selection.bookmarkID == nil ? tr("Use this choice for %@", name) : tr("Remember for This Bookmark"))
            }
            Spacer(minLength: 2)
            Toggle(isOn: $selection.isPrivate) {
                Label(tr("Private Browsing"), systemImage: "eyeglasses")
            }
            .toggleStyle(.switch).controlSize(.small)
            .disabled(!selection.isPrivate && !model.browsers.contains { $0.chromium != nil })
            .help(tr("Chrome and Brave only"))
        }.font(.system(size: 12)).padding(.horizontal, 3)
    }

    private var grid: some View {
        let items = Array(repeating: GridItem(.flexible(), spacing: 8), count: columns)
        return LazyVGrid(columns: items, spacing: 8) {
            ForEach(Array(model.browsers.enumerated()), id: \.element.id) { index, browser in
                BrowserTile(browser: browser, focused: selection.focus == index, model: model,
                            selection: selection, hasProfiles: hasProfiles, accent: accent,
                            action: { choose(index) }, settings: settings).id(index)
            }
        }
    }
}

private struct BrowserTile: View {
    let browser: Browser
    let focused: Bool
    let model: AppModel
    let selection: Selection
    let hasProfiles: Bool
    let accent: Color
    let action: () -> Void
    let settings: (SettingsPage) -> Void
    @ViewState private var hovered = false
    private var unavailable: Bool { selection.isPrivate && browser.chromium == nil }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: action) {
            VStack(spacing: 3) {
                Image(nsImage: browser.icon)
                    .resizable().interpolation(.high).frame(width: 48, height: 48)
                Text(verbatim: browser.name).font(.system(size: 13, weight: .medium))
                    .lineLimit(1).truncationMode(.tail)
            }
            .padding(.horizontal, 5).padding(.bottom, hasProfiles ? 20 : 0)
            .frame(maxWidth: .infinity, minHeight: hasProfiles ? 100 : 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            if !model.profiles(browser.id).isEmpty || selection.profiles[browser.id] != nil {
                profileMenu.padding(.bottom, 5)
            }
        }
        .background(shape.fill(Color(nsColor: .controlBackgroundColor).opacity(0.58)))
        .background(shape.fill(focused ? accent.opacity(0.20) : Color.primary.opacity(hovered ? 0.13 : 0)))
        .overlay(shape.strokeBorder(focused ? accent : .clear, lineWidth: 1.5))
        .contextMenu {
            if browser.chromium != nil {
                Button(tr("Manage Profiles…")) { settings(.profiles) }
            }
        }
        .onHover { hovered = $0 && !unavailable }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .disabled(unavailable).opacity(unavailable ? 0.4 : 1)
        .help(unavailable ? tr("Chrome and Brave only") : browser.name)
    }

    private var profileMenu: some View {
        let target = Target(browserID: browser.id, profile: selection.profiles[browser.id])
        return Menu {
            Button { selection.profiles[browser.id] = nil } label: {
                if target.profile == nil { Label(tr("Default"), systemImage: "checkmark") }
                else { Text(tr("Default")) }
            }
            ForEach(model.profiles(browser.id)) { profile in
                Button { selection.profiles[browser.id] = profile.directory } label: {
                    let name = model.profileLabel(Target(browserID: browser.id, profile: profile.directory)) ?? profile.name
                    if profile.directory == target.profile { Label(name, systemImage: "checkmark") }
                    else { Text(verbatim: name) }
                }
            }
            Divider()
            Button(tr("Manage Profiles…")) {
                settings(.profiles)
            }
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: model.profileLabel(target) ?? tr("Default")).lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(target.profile == nil ? Color.secondary : accent)
            .padding(.horizontal, 6).frame(height: 20).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel(tr("Profile"))
        .accessibilityValue(model.profileLabel(target) ?? tr("Default"))
        .help(model.profileLabel(target) ?? tr("Profile"))
        .padding(.horizontal, 6)
    }
}

struct SymbolButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @ViewState private var hovered = false

    init(_ symbol: String, label: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovered ? .primary : .secondary)
                .frame(width: 26, height: 26)
                .background(Color.primary.opacity(hovered ? 0.09 : 0), in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }.help(label).accessibilityLabel(label)
    }
}
