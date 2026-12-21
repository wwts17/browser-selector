import Foundation
import SelectorCore
import Testing

private let chrome = Target(browserID: Chromium.chrome.id)
private let brave = Target(browserID: Chromium.brave.id, profile: "Profile 2", isPrivate: true)
private let safari = Target(browserID: "com.apple.Safari")
private func link(_ raw: String) -> OpenRequest { OpenRequest(URL(string: raw)!)! }

@Test func exactAndNestedRulesWinRegardlessOfOrder() {
    var config = Configuration()
    config.rules = [
        Rule(pattern: "*.dev.example.com", target: brave),
        Rule(pattern: "one.dev.example.com", target: chrome),
        Rule(pattern: "*.example.com", target: safari)
    ]
    for _ in 0..<2 {
        #expect(config.match(link("https://ONE.dev.Example.com.:2000/a?x=1#z")) == chrome)
        #expect(config.match(link("http://a.b.dev.example.com")) == brave)
        #expect(config.match(link("https://dev.example.com")) == safari)
        for other in ["example.com", "otherexample.com.invalid", "foo.example.com.invalid", "foo.example.com@outside.example"] {
            #expect(config.match(link("https://" + other)) == nil)
        }
        config.rules.reverse()
    }
    config.rules = [Rule(pattern: "*.site.example", target: chrome)]
    #expect(config.match(link("https://othersite.example")) == nil)
}

@Test func normalizeRules() {
    #expect(HostPattern.normalize("  *.ExAmPLE.COM.\n") == "*.example.com")
    #expect(HostPattern.normalize("LOCALHOST") == "localhost")
    #expect(HostPattern.normalize("[::1]") == "::1")
    #expect(HostPattern.normalize("127.0.0.1") == "127.0.0.1")
    #expect(HostPattern.normalize("BÜCHER.example") == "xn--bcher-kva.example")
    #expect(link("https://bücher.example").host == "xn--bcher-kva.example")
    for invalid in ["", ".", "*", "*.*.org", "a..b", "*.127.0.0.1", "api.*.org", "-a.net",
                    "example.com/#", "localhost:3000", "https://a.example", "user@example.com", "foo bar"] {
        #expect(HostPattern.normalize(invalid) == nil)
    }
}

@Test func rememberUpdatesOnlyTheExactHost() {
    var config = Configuration()
    config.rules = [
        Rule(pattern: "host.example.com", target: chrome, isEnabled: false),
        Rule(pattern: "*.example.com", target: safari)
    ]
    let host = link("http://host.example.com:4000")
    let id = config.rules[0].id
    #expect(config.match(host) == safari)
    config.remember(host: host.host!, target: brave)
    #expect(config.rules.count == 2)
    #expect(config.rules[0].id == id)
    #expect(config.match(host) == brave)
    config.remember(host: "localhost", target: chrome)
    #expect(config.match(link("http://localhost:1234")) == chrome)
    #expect(config.match(link("http://127.0.0.1:1234")) == nil)
}

@Test func localHTMLAlwaysAsks() {
    var config = Configuration()
    config.remember(host: "localhost", target: chrome)
    for name in ["Local file.htm", "a #b.HTML"] {
        let input = OpenRequest(URL(fileURLWithPath: "/tmp/" + name))!
        #expect(input.host == nil)
        #expect(config.match(input) == nil)
    }
    for invalid in ["mailto:x@example.com", "ssh://host", "file:///tmp/doc.pdf", "file://outside.example/doc.html"] {
        #expect(OpenRequest(URL(string: invalid)!) == nil)
    }
}

@Test func saveAndReloadRules() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = SettingsFile(url: root.appending(path: "BrowserSelector/settings.json"))
    var config = try file.load()
    #expect(config == Configuration())
    config.remember(host: "example.com", target: brave)
    config.previousHandlers = ["https": "com.google.Chrome"]
    config.manualProfiles = [Profile(browser: .brave, directory: "Profile 2", name: "Work")]
    try file.save(config)
    #expect(try file.load() == config)
    config.rules[0].isEnabled = false
    try file.save(config)
    #expect(try file.load() == config)
    try Data("broken".utf8).write(to: file.url)
    #expect(throws: DecodingError.self) { try file.load() }
}
