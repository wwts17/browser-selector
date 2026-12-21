import AppKit
import Observation
import SelectorCore
import UniformTypeIdentifiers

extension AppAppearance {
    @MainActor var native: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension Handler {
    static let web: [Handler] = [.https, .http]

    @MainActor var current: URL? {
        switch self {
        case .html: NSWorkspace.shared.urlForApplication(toOpen: UTType.html)
        case .http, .https: NSWorkspace.shared.urlForApplication(toOpen: URL(string: "\(rawValue)://example.invalid/")!)
        }
    }

    @MainActor func set(_ url: URL) async throws {
        switch self {
        case .html: try await NSWorkspace.shared.setDefaultApplication(at: url, toOpen: UTType.html)
        case .http, .https: try await NSWorkspace.shared.setDefaultApplication(at: url, toOpenURLsWithScheme: rawValue)
        }
    }
}

@MainActor @Observable
final class AppModel {
    var page = SettingsPage.bookmarks
    var sidebarFocus: SettingsPage?
    var editingRule: Rule?
    var addingProfile: Chromium?
    let bookmarks = BookmarkModel()
    @ObservationIgnored var languageChanged: (() -> Void)?

    func navigate(_ page: SettingsPage, search: Bool = false) {
        let alreadyVisible = self.page == page
        self.page = page
        sidebarFocus = nil
        if page == .bookmarks {
            bookmarks.load()
            bookmarks.focusSearch = search
            if alreadyVisible { bookmarks.applyFocus() }
        }
    }

    var language: String {
        get { AppLanguage.shared.code }
        set {
            do {
                try update { $0.language = newValue }
                AppLanguage.shared.select(newValue)
                languageChanged?()
            } catch { message = explanation(error) }
        }
    }

    var appearance: AppAppearance {
        get { configuration.appearance ?? .system }
        set {
            do {
                try update { $0.appearance = newValue }
                NSApp.appearance = newValue.native
            } catch { message = tr("Could not save changes. %@", explanation(error)) }
        }
    }

    private let file: SettingsFile
    private(set) var configuration = Configuration()
    private(set) var browsers: [Browser] = []
    private(set) var profileLists: [Chromium: ProfileList] = [:]
    private(set) var handlers: [Handler: URL] = [:]
    private(set) var changingDefaults = false
    private(set) var loadFailed = false
    var message: String?

    init(file: SettingsFile = SettingsFile(url: URL.applicationSupportDirectory
            .appending(path: "BrowserSelector/settings.json")),
         browsers: [Browser] = [], profileLists: [Chromium: ProfileList] = [:]) {
        self.file = file
        self.browsers = browsers
        self.profileLists = profileLists
        do {
            configuration = try file.load()
        } catch {
            loadFailed = true
        }
        AppLanguage.shared.select(configuration.language)
    }

    func refresh() {
        browsers = Browser.discover()
        refreshProfiles()
        refreshHandlers()
    }

    func refreshProfiles() {
        profileLists = [:]
        for browser in browsers.compactMap(\.chromium) {
            profileLists[browser] = ProfileList(browser, manual: configuration.manualProfiles)
        }
    }

    func refreshHandlers() {
        handlers = Handler.allCases.reduce(into: [:]) { $0[$1] = $1.current }
    }

    func browser(_ id: String) -> Browser? { browsers.first { $0.id == id } }

    func profiles(_ id: String) -> [Profile] {
        guard let engine = Chromium(rawValue: id) else { return [] }
        return profileLists[engine]?.profiles ?? []
    }

    func profileLabel(_ target: Target) -> String? {
        guard let dir = target.profile else { return nil }
        let available = profiles(target.browserID)
        guard let item = available.first(where: { $0.directory == dir }) else { return tr("%@ (unavailable)", dir) }
        return available.filter({ $0.name == item.name }).count > 1 ? "\(item.name) · \(dir)" : item.name
    }

    func open(_ link: OpenRequest, in target: Target) async throws {
        if browsers.isEmpty { browsers = Browser.discover() }
        guard let selected = browser(target.browserID) else { throw Target.LaunchError.unavailable }
        // Re-check before launch, as a profile may have been removed while the picker was open.
        if target.profile != nil { refreshProfiles() }
        try await selected.open(link, target: target, profiles: profiles(target.browserID))
    }

    func update(_ change: (inout Configuration) -> Void) throws {
        if loadFailed {
            // Protect an existing unreadable file until the user actually requests a change.
            let copy = file.url.deletingLastPathComponent().appending(path: "settings-\(UUID().uuidString).bak")
            try FileManager.default.copyItem(at: file.url, to: copy)
            loadFailed = false
        }
        var next = configuration
        change(&next)
        try file.save(next)
        configuration = next
    }

    func edit(_ change: (inout Configuration) -> Void) {
        do { try update(change) }
        catch { message = tr("Could not save changes. %@", explanation(error)) }
    }

    func isSelector(_ type: Handler) -> Bool {
        guard let url = handlers[type], let selector = Bundle.main.bundleIdentifier else { return false }
        return Bundle(url: url)?.bundleIdentifier == selector
    }

    var handlesWebLinks: Bool { Handler.web.allSatisfy { isSelector($0) } }

    func changeDefaults(_ types: [Handler], restore: Bool) async {
        guard !changingDefaults else { return }
        changingDefaults = true
        defer {
            refreshHandlers()
            changingDefaults = false
        }
        refreshHandlers()
        do {
            guard let selector = Bundle.main.bundleIdentifier else { throw DefaultChange.Failure.unknownDefault }
            let change = try DefaultChange(types, selector: selector,
                current: handlers.compactMapValues { Bundle(url: $0)?.bundleIdentifier },
                backup: configuration.previousHandlers, restore: restore)
            let requested: [(Handler, URL)] = try change.requested.map { type, id in
                if id == selector { return (type, Bundle.main.bundleURL) }
                guard let prior = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
                    throw DefaultChange.Failure.noBackup
                }
                return (type, prior)
            }
            if !change.originals.isEmpty {
                try update { $0.previousHandlers.merge(change.originals) { _, new in new } }
            }
            for (type, url) in requested {
                if type.current == url { continue }
                try await type.set(url)
            }
            if requested.contains(where: { type, url in
                type.current.flatMap { Bundle(url: $0)?.bundleIdentifier } != Bundle(url: url)?.bundleIdentifier
            }) {
                message = tr("The association is pending. Check System Settings or Finder.")
            }
        } catch {
            message = tr("Could not change the default. %@", explanation(error))
        }
    }
}
