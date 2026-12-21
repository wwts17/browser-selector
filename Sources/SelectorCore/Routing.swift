import Darwin
import Foundation

package struct OpenRequest: Hashable, Sendable {
    package let url: URL
    package let host: String?

    package init?(_ url: URL) {
        if url.isFileURL {
            guard ["htm", "html"].contains(url.pathExtension.lowercased()),
                  url.host?.isEmpty != false || url.host?.lowercased() == "localhost" else { return nil }
            host = nil
        } else {
            guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
                  let name = url.host, !name.isEmpty else { return nil }
            host = HostPattern.normalizeHost(name)
        }
        self.url = url
    }
}

package enum HostPattern {
    // Rule text is a hostname, never a URL. Keep ports, credentials and paths out of matching.
    package static func normalize(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let wildcard = text.hasPrefix("*.")
        let raw = wildcard ? String(text.dropFirst(2)) : text
        guard let host = normalizeHost(raw) else { return nil }
        if wildcard {
            var ipv4 = in_addr()
            guard !host.contains(":"), inet_pton(AF_INET, host, &ipv4) != 1 else { return nil }
            return "*." + host
        }
        return host
    }

    static func normalizeHost(_ raw: String) -> String? {
        if raw.contains(":") {
            let ip = raw.hasPrefix("[") && raw.hasSuffix("]") ? String(raw.dropFirst().dropLast()) : raw
            var bytes = in6_addr()
            guard !ip.utf8.contains(0), inet_pton(AF_INET6, ip, &bytes) == 1 else { return nil }
            var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            guard inet_ntop(AF_INET6, &bytes, &buffer, socklen_t(buffer.count)) != nil else { return nil }
            return buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        }

        guard !raw.isEmpty, raw.unicodeScalars.allSatisfy({
            !$0.isASCII || CharacterSet.alphanumerics.contains($0) || "-._".unicodeScalars.contains($0)
        }), var ascii = URL(string: "https://" + raw)?.host?.lowercased() else { return nil }
        if ascii.hasSuffix(".") { ascii.removeLast() }
        let labels = ascii.split(separator: ".", omittingEmptySubsequences: false)
        guard ascii.utf8.count <= 253, labels.allSatisfy({ label in
            (1...63).contains(label.utf8.count) && !label.hasPrefix("-") && !label.hasSuffix("-")
                && label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        }) else { return nil }
        return ascii
    }
}

package struct Rule: Codable, Hashable, Identifiable, Sendable {
    package let id: UUID
    package var pattern: String
    package var target: Target
    package var isEnabled: Bool

    package init(id: UUID = UUID(), pattern: String, target: Target, isEnabled: Bool = true) {
        self.id = id
        self.pattern = pattern
        self.target = target
        self.isEnabled = isEnabled
    }
}

package enum AppAppearance: String, Codable, CaseIterable, Sendable {
    case system, light, dark

    package init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .system
    }
}

package struct Configuration: Codable, Equatable, Sendable {
    package var language: String?
    // Older settings files have no appearance override.
    package var appearance: AppAppearance?
    package var rules: [Rule] = []
    package var manualProfiles: [Profile] = []
    package var previousHandlers: [String: String] = [:]

    package init() {}

    package func match(_ link: OpenRequest) -> Target? {
        guard let host = link.host else { return nil }
        var best: Rule?
        for rule in rules where rule.isEnabled {
            if rule.pattern == host { return rule.target }
            // Include the leading dot so a wildcard never matches the apex or an unrelated suffix.
            if rule.pattern.hasPrefix("*."), host.hasSuffix(rule.pattern.dropFirst()),
               rule.pattern.count > (best?.pattern.count ?? 0) {
                best = rule
            }
        }
        return best?.target
    }

    package mutating func remember(host: String, target: Target) {
        if let index = rules.firstIndex(where: { $0.pattern == host }) {
            rules[index].target = target
            rules[index].isEnabled = true
        } else {
            rules.append(Rule(pattern: host, target: target))
        }
    }
}

package struct SettingsFile {
    package let url: URL
    package init(url: URL) { self.url = url }

    package func load() throws -> Configuration {
        do {
            return try JSONDecoder().decode(Configuration.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return Configuration()
        }
    }

    package func save(_ configuration: Configuration) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(configuration)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
