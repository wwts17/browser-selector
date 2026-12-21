import AppKit
import SelectorCore

@MainActor
struct Browser: Identifiable {
    let id: String
    let url: URL
    let name: String
    let icon: NSImage
    var chromium: Chromium? { Chromium(rawValue: id) }

    static func name(for url: URL) -> String {
        if let id = Bundle(url: url)?.bundleIdentifier, let chromium = Chromium(rawValue: id) {
            return chromium.name
        }
        return url.deletingPathExtension().lastPathComponent
    }

    static func discover() -> [Browser] {
        let workspace = NSWorkspace.shared
        let web = workspace.urlsForApplications(toOpen: URL(string: "https://example.invalid/")!)
        let http = Set(workspace.urlsForApplications(toOpen: URL(string: "http://example.invalid/")!))
        let priority = [Chromium.chrome.id, Chromium.brave.id, "com.apple.Safari"]
        var seen = Set<String>()
        var found: [Browser] = []
        for url in web where http.contains(url) {
            // Earlier local builds may still be registered under a different identifier.
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
                  id != Bundle.main.bundleIdentifier, bundle.executableURL?.lastPathComponent != "BrowserSelector",
                  seen.insert(id.lowercased()).inserted else { continue }
            let image = workspace.icon(forFile: url.path)
            image.size = NSSize(width: 64, height: 64)
            found.append(Browser(id: id, url: url, name: name(for: url), icon: image))
        }
        return found.sorted {
            let a = priority.firstIndex(of: $0.id) ?? priority.count
            let b = priority.firstIndex(of: $1.id) ?? priority.count
            return a != b ? a < b : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    func open(_ link: OpenRequest, target: Target, profiles: [Profile]) async throws {
        guard id == target.browserID, id != Bundle.main.bundleIdentifier,
              FileManager.default.fileExists(atPath: url.path), Bundle(url: url)?.bundleIdentifier == id
        else { throw Target.LaunchError.unavailable }
        if target.isPrivate,
           let policy = CFPreferencesCopyAppValue("IncognitoModeAvailability" as CFString, id as CFString) as? NSNumber,
           policy.intValue == 1 {
            throw Target.LaunchError.privateModeDisabled
        }
        let options = NSWorkspace.OpenConfiguration()
        options.allowsRunningApplicationSubstitution = false
        options.addsToRecentItems = false
        options.promptsUserIfNeeded = false
        switch try target.launch(for: link, profiles: profiles) {
        case .standard(let input):
            _ = try await NSWorkspace.shared.open([input], withApplicationAt: url, configuration: options)
        case .chromium(let arguments):
            // AppKit only delivers arguments to a new instance. Chromium forwards them to
            // its existing process when already running. Do not also send an open-URL event.
            options.createsNewApplicationInstance = true
            options.arguments = arguments
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: options)
        }
    }
}

struct ProfileList {
    var profiles: [Profile] = []
    var warning: String?

    init(profiles: [Profile]) {
        self.profiles = profiles
    }

    init(_ browser: Chromium, manual: [Profile]) {
        let root = browser.dataDirectory
        var merged: [Profile] = []
        do {
            let data = try Data(contentsOf: root.appending(path: "Local State"))
            merged = try browser.profiles(from: data)
        } catch is DecodingError {
            warning = "Unknown profile format."
        } catch CocoaError.fileReadNoSuchFile {
            warning = "Launch the browser once to create profiles."
        } catch CocoaError.fileReadNoPermission {
            warning = "Profile access is restricted."
        } catch {
            warning = "Could not read profiles."
        }
        for profile in manual where profile.browserID == browser.id {
            merged.removeAll { $0.directory == profile.directory }
            merged.append(profile)
        }
        profiles = merged.filter { $0.isInstalled(in: root) }
    }
}
