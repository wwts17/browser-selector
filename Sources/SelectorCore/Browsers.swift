import Foundation

package enum Chromium: String, CaseIterable, Identifiable, Sendable {
    case chrome = "com.google.Chrome"
    case brave = "com.brave.Browser"

    package var id: String { rawValue }
    package var name: String { self == .chrome ? "Chrome" : "Brave" }
    package var dataDirectory: URL {
        URL.applicationSupportDirectory.appending(path:
            self == .chrome ? "Google/Chrome" : "BraveSoftware/Brave-Browser", directoryHint: .isDirectory)
    }

    package func profiles(from data: Data) throws -> [Profile] {
        struct State: Decodable {
            struct Profiles: Decodable {
                struct Info: Decodable {
                    var name: String?
                    var is_ephemeral: Bool?
                    var is_omitted_from_profile_list: Bool?
                }
                var info_cache: [String: Info]
            }
            var profile: Profiles
        }
        let entries = try JSONDecoder().decode(State.self, from: data).profile.info_cache
        return entries.compactMap { directory, info in
            guard Profile.validDirectory(directory), info.is_ephemeral != true,
                  info.is_omitted_from_profile_list != true else { return nil }
            return Profile(browser: self, directory: directory, name: info.name ?? "")
        }
        .sorted { $0.directory.localizedStandardCompare($1.directory) == .orderedAscending }
    }
}

package struct Profile: Identifiable, Codable, Equatable, Sendable {
    package let browserID: String
    package let directory: String
    package var name: String
    package var id: String { browserID + "/" + directory }

    package init(browser: Chromium, directory: String, name: String) {
        self.browserID = browser.id
        self.directory = directory
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = label.isEmpty ? directory : label
    }

    package static func validDirectory(_ directory: String) -> Bool {
        if directory == "Default" { return true }
        guard directory.hasPrefix("Profile ") else { return false }
        let suffix = directory.dropFirst("Profile ".count)
        return !suffix.isEmpty && suffix.allSatisfy { $0.isASCII && $0.isNumber }
    }

    // Never turn a missing/deleted profile into a new empty one.
    package func isInstalled(in root: URL) -> Bool {
        guard Self.validDirectory(directory) else { return false }
        let folder = root.appending(path: directory, directoryHint: .isDirectory)
        return FileManager.default.fileExists(atPath: folder.appending(path: "Preferences").path)
    }
}

package struct Target: Codable, Hashable, Sendable {
    package var browserID: String
    package var profile: String?
    package var isPrivate: Bool

    package init(browserID: String, profile: String? = nil, isPrivate: Bool = false) {
        self.browserID = browserID
        self.profile = profile
        self.isPrivate = isPrivate
    }

    package enum LaunchError: Error {
        case unsupportedMode, missingProfile, unavailable, privateModeDisabled
    }

    package enum Launch: Equatable {
        case standard(URL)
        case chromium([String])
    }

    package func launch(for link: OpenRequest, profiles: [Profile]) throws -> Launch {
        guard profile != nil || isPrivate else { return .standard(link.url) }
        guard Chromium(rawValue: browserID) != nil else { throw LaunchError.unsupportedMode }
        var arguments = [String]()
        if let profile {
            guard Profile.validDirectory(profile),
                  profiles.contains(where: { $0.browserID == browserID && $0.directory == profile })
            else { throw LaunchError.missingProfile }
            arguments.append("--profile-directory=" + profile)
        }
        if isPrivate { arguments.append("--incognito") }
        arguments.append(link.url.absoluteString)
        return .chromium(arguments)
    }
}
