import Foundation
import Testing

private let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func catalog(_ locale: String) throws -> [String: String] {
    let file = root.appending(path: "Resources/\(locale).lproj/Localizable.strings")
    let data = try Data(contentsOf: file)
    let values = try PropertyListSerialization.propertyList(from: data, format: nil)
    return try #require(values as? [String: String])
}

@Test func translationsMatchSourceKeysAndFormatArguments() throws {
    let en = try catalog("en")
    let zh = try catalog("zh-Hans")
    #expect(Set(en.keys) == Set(zh.keys))
    let formats = try NSRegularExpression(pattern: #"%(\d+\$)?[-+ .#\d]*(?:hh|ll|[hlzjtL])?[@%a-zA-Z]"#)
    func arguments(_ value: String) -> [String] {
        formats.matches(in: value, range: NSRange(value.startIndex..., in: value)).map {
            (value as NSString).substring(with: $0.range)
        }
    }
    for (key, value) in en {
        let translated = try #require(zh[key])
        #expect(!translated.isEmpty)
        #expect(arguments(value) == arguments(translated), "Invalid placeholders for \(key)")
    }

    // Profile discovery also returns localization keys for the profiles page.
    let keys = try NSRegularExpression(pattern: #"(?:\btr\(|\bwarning = )"([^"]+)""#)
    let source = root.appending(path: "Sources/BrowserSelector")
    var used = Set<String>()
    for url in try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
        where url.pathExtension == "swift" {
        let code = try String(contentsOf: url, encoding: .utf8)
        for match in keys.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
            used.insert((code as NSString).substring(with: match.range(at: 1)))
        }
    }
    #expect(used == Set(en.keys))
}

@Test func repositoryTextUsesEnglishOutsideLocalizedContent() throws {
    let files = try #require(FileManager.default.enumerator(at: root,
        includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]))
    let ignored = [".git", ".build", ".swiftpm", "dist", "Resources/zh-Hans.lproj",
                   "Tests/SelectorCoreTests/i18n", "README.zh-CN.md"]
    let han = try NSRegularExpression(pattern: #"[\p{Han}\u3000-\u303F\uFF01-\uFF60]"#)
    for case let file as URL in files {
        let relative = String(file.path.dropFirst(root.path.count + 1))
        if ignored.contains(relative) {
            files.skipDescendants()
            continue
        }
        let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
        #expect(han.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) == nil,
                "Move localized content out of \(relative)")
    }
}
