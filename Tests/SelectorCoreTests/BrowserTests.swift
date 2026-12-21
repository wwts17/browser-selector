import Foundation
import SelectorCore
import Testing

private let url = URL(string: "https://localhost:8989/a%20file?x=one%26two&name=%E4%B8%AD#section")!
private let request = OpenRequest(url)!
private let profile = Profile(browser: .chrome, directory: "Profile 2", name: "Development")
private let normal = Target(browserID: "com.apple.Safari")
private let custom = Target(browserID: Chromium.chrome.id, profile: "Profile 2", isPrivate: true)

@Test func parseBrowserMetadata() throws {
    let fixture = """
    {"profile":{"info_cache":{
      "Default":{"name":"Personal","unused_key":"ignored"},
      "Profile 2":{"name":"Development"},
      "Profile 3":{"is_ephemeral":true},
      "Profile 4":{"is_omitted_from_profile_list":true},
      "Guest Profile":{}, "System Profile":{}, "../dir":{},
      "Profile 12":{"name":""}
    }}}
    """
    let parsed = try Chromium.chrome.profiles(from: Data(fixture.utf8))
    #expect(parsed.map(\.directory) == ["Default", "Profile 2", "Profile 12"])
    #expect(parsed.map(\.name) == ["Personal", "Development", "Profile 12"])
    #expect(parsed[1] == profile)
    #expect(throws: DecodingError.self) { try Chromium.brave.profiles(from: Data("{}".utf8)) }
}

@Test func validateProfileFolders() throws {
    for invalid in ["", "..", "Profile", "Profile ", "Profile 9/../Default", "--incognito", "Profile -1"] {
        #expect(!Profile.validDirectory(invalid))
    }
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let directory = root.appending(path: profile.directory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    #expect(!profile.isInstalled(in: root))
    try Data().write(to: directory.appending(path: "Preferences"))
    #expect(profile.isInstalled(in: root))
    try FileManager.default.removeItem(at: directory)
    #expect(!profile.isInstalled(in: root))
}

@Test func preserveURLsAndArguments() throws {
    #expect(try normal.launch(for: request, profiles: []) == .standard(url))
    #expect(try custom.launch(for: request, profiles: [profile]) ==
        .chromium(["--profile-directory=Profile 2", "--incognito", url.absoluteString]))
    let privateBrave = Target(browserID: Chromium.brave.id, isPrivate: true)
    let local = URL(fileURLWithPath: "/tmp/Report #1 & 2.html")
    #expect(try privateBrave.launch(for: OpenRequest(local)!, profiles: []) ==
        .chromium(["--incognito", local.absoluteString]))
    let brave = Target(browserID: Chromium.brave.id, profile: "Default")
    #expect(try brave.launch(for: request, profiles: [Profile(browser: .brave, directory: "Default", name: "")]) ==
        .chromium(["--profile-directory=Default", url.absoluteString]))
}

@Test func neverSilentlyDowngrade() {
    #expect(throws: Target.LaunchError.self) { try custom.launch(for: request, profiles: []) }
    let mismatch = Profile(browser: .brave, directory: "Profile 2", name: "Work")
    #expect(throws: Target.LaunchError.self) { try custom.launch(for: request, profiles: [mismatch]) }
    let unsupported = Target(browserID: normal.browserID, isPrivate: true)
    #expect(throws: Target.LaunchError.self) { try unsupported.launch(for: request, profiles: []) }
}

@Test func queueHandlesFailuresAndNewArrivals() {
    var queue = LinkQueue()
    var config = Configuration()
    let second = OpenRequest(URL(string: "https://other.example/")!)!
    config.remember(host: "localhost", target: custom)
    queue.add([request, second])
    #expect(queue.next(config) == .open(request, custom))
    queue.add([second])
    #expect(queue.next(config) == .busy)
    #expect(queue.failed() == request)
    #expect(queue.next(config) == .busy)
    #expect(queue.choose() == true)
    #expect(queue.choose() == false)
    queue.finish()
    #expect(queue.count == 2)
    #expect(queue.next(config) == .show(second))
    queue.finish() // Escape cancels only this request.
    #expect(queue.next(config) == .show(second))
    queue.finish()
    #expect(queue.next(config) == .idle)
}

@Test func queueUsesNewlySavedRuleForNextRequest() {
    var queue = LinkQueue()
    var config = Configuration()
    queue.add([request, request])
    #expect(queue.next(config) == .show(request))
    #expect(queue.choose() == true)
    config.remember(host: request.host!, target: normal)
    queue.finish()
    #expect(queue.next(config) == .open(request, normal))
}
