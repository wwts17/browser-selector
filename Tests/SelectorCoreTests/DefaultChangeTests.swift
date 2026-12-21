import SelectorCore
import Testing

private let selector = "local.selector"
private let chrome = Chromium.chrome.id
private let safari = "com.apple.Safari"

@Test func backUpBothSchemesBeforeSettingEither() throws {
    let setup = try DefaultChange([.https, .http], selector: selector,
                                  current: [.http: chrome, .https: safari, .html: "another.editor"],
                                  backup: [:], restore: false)
    #expect(setup.originals == ["http": chrome, "https": safari])
    #expect(setup.requested.map(\.bundleID) == [selector, selector])
    let restore = try DefaultChange([.https, .http], selector: selector,
                                    current: [.http: selector, .https: selector],
                                    backup: setup.originals, restore: true)
    #expect(restore.originals.isEmpty)
    #expect(restore.requested.map(\.handler) == [.https, .http])
    #expect(restore.requested.map(\.bundleID) == [safari, chrome])
}

@Test func partialChangeLeavesOtherHandlersAlone() throws {
    let change = try DefaultChange([.https, .http], selector: selector,
                                   current: [.http: chrome, .https: selector],
                                   backup: ["https": safari], restore: false)
    #expect(change.originals == ["http": chrome])
    let restore = try DefaultChange([.https, .http], selector: selector,
                                    current: [.http: chrome, .https: selector],
                                    backup: ["https": safari], restore: true)
    #expect(restore.requested.map(\.handler) == [.https])
    #expect(restore.requested.map(\.bundleID) == [safari])
}

@Test func independentHTMLAndMissingBackup() throws {
    let change = try DefaultChange([.html], selector: selector,
                                   current: [.html: chrome, .http: selector], backup: [:], restore: false)
    #expect(change.originals == ["html": chrome])
    #expect(throws: DefaultChange.Failure.self) {
        try DefaultChange([.html], selector: selector, current: [.html: selector], backup: [:], restore: true)
    }
    #expect(throws: DefaultChange.Failure.self) {
        try DefaultChange([.http], selector: selector, current: [:], backup: [:], restore: false)
    }
}
