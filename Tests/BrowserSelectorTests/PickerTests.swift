import AppKit
import SelectorCore
import SwiftUI
import Testing
@testable import BrowserSelector

@MainActor private func sampleBrowsers(loadIcons: Bool = false) -> [Browser] {
    let apps = [(Chromium.chrome.id, "Google Chrome", "Chrome"),
                (Chromium.brave.id, "Brave Browser", "Brave"),
                ("com.apple.Safari", "Safari", "Safari")]
    return apps.map { id, file, name in
        let url = URL(fileURLWithPath: "/Applications/\(file).app")
        let asset = id == "com.apple.Safari" ? "AppIconUpdated.icns" : "app.icns"
        // Only opt-in documentation snapshots need icons from installed applications.
        let icon: NSImage
        if loadIcons {
            icon = NSImage(contentsOf: url.appending(path: "Contents/Resources/" + asset))
                ?? NSWorkspace.shared.icon(forFile: url.path)
        } else {
            icon = NSImage(size: NSSize(width: 64, height: 64))
        }
        icon.size = NSSize(width: 64, height: 64)
        return Browser(id: id, url: url, name: name, icon: icon)
    }
}

@MainActor @Test func chooserSkipsIneligibleBrowsersAndCountsOnlyWaitingItems() {
    let state = Selection(link: OpenRequest(URL(string: "https://example.com")!)!,
                          count: 1, warning: nil, bookmarkID: nil, bookmarkTitle: nil)
    let browsers = sampleBrowsers()
    #expect(state.waiting == 0)
    #expect(state.canBookmark)
    let file = Selection(link: OpenRequest(URL(fileURLWithPath: "/tmp/sample.html"))!,
                         count: 1, warning: nil, bookmarkID: nil, bookmarkTitle: nil)
    #expect(!file.canBookmark)
    state.count = 3
    #expect(state.waiting == 2)
    state.move(123, browsers: browsers)
    #expect(state.focus == 2)
    state.isPrivate = true
    state.ensureFocus(in: browsers)
    #expect(state.focus == 0)
    state.move(123, browsers: browsers)
    #expect(state.focus == 1)
    state.move(124, browsers: browsers)
    #expect(state.focus == 0)
    state.ensureFocus(in: [])
    #expect(state.focus == 0)
}

@MainActor @Test func generalSettingsApplyAndSurviveRelaunch() throws {
    let app = NSApplication.shared
    let previous = app.appearance
    let language = AppLanguage.shared.code
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        app.appearance = previous
        AppLanguage.shared.select(language)
        try? FileManager.default.removeItem(at: root)
    }
    let file = SettingsFile(url: root.appending(path: "settings.json"))
    let model = AppModel(file: file)
    #expect(model.appearance == .system)
    #expect(AppLanguage.shared.code == "zh-Hans")
    @Bindable var settings = model
    $settings.language.wrappedValue = "en"
    #expect(AppLanguage.shared.code == "en")
    #expect(AppModel(file: file).language == "en")
    for choice in [AppAppearance.dark, .light, .system] {
        $settings.appearance.wrappedValue = choice
        #expect(app.appearance?.name == choice.native?.name)
        #expect(AppModel(file: file).appearance == choice)
    }
    #expect(app.appearance == nil)
}

@MainActor @Test func pickerHandlesLongLinksAndChangingBrowserCounts() throws {
    _ = NSApplication.shared
    let previous = AppLanguage.shared.code
    defer { AppLanguage.shared.select(previous) }
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let link = try #require(OpenRequest(URL(string: "https://subdomain.example.org/" + String(repeating: "path/", count: 40))!))
    let selection = Selection(link: link, count: 12, warning: nil, bookmarkID: UUID(),
                              bookmarkTitle: String(repeating: "A very long bookmark title ", count: 8))
    let apps = sampleBrowsers() + (1...6).map {
        Browser(id: "sample.\($0)", url: root, name: "Test Browser \($0)", icon: NSImage(size: .init(width: 48, height: 48)))
    }
    for count in [0, 1, 2, 3, 5, 9] {
        let model = AppModel(file: SettingsFile(url: root.appending(path: "settings.json")),
                             browsers: Array(apps.prefix(count)))
        AppLanguage.shared.select("en")
        let view = PickerView(model: model, selection: selection, choose: { _ in }, cancel: {}, settings: { _ in })
        let size = NSHostingView(rootView: view).fittingSize
        #expect(size.width == (count < 3 ? 400 : 430))
        #expect(size.height <= (count <= 3 ? 195 : 285))
    }
}

@MainActor @Test func compactChooserLayout() throws {
    let app = NSApplication.shared
    let previous = app.appearance
    let language = AppLanguage.shared.code
    defer {
        app.appearance = previous
        AppLanguage.shared.select(language)
    }
    let file = SettingsFile(url: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    let profiles = Dictionary(uniqueKeysWithValues: Chromium.allCases.map { browser in
        (browser, ProfileList(profiles: [Profile(browser: browser, directory: "Profile 1", name: "Work")]))
    })
    let output = ProcessInfo.processInfo.environment["BROWSER_SELECTOR_SCREENSHOTS"]
    let model = AppModel(file: file, browsers: sampleBrowsers(loadIcons: output != nil), profileLists: profiles)
    AppLanguage.shared.select("en")
    let link = try #require(OpenRequest(URL(string: "https://www.swift.org/documentation/")!))
    for mode in [AppAppearance.light, .dark] {
        app.appearance = mode.native
        let state = Selection(link: link, count: 1, warning: nil, bookmarkID: UUID(),
                              bookmarkTitle: "Swift Documentation")
        state.profiles[Chromium.brave.id] = "Profile 1"
        #expect(!state.canBookmark)
        state.focus = mode == .light ? 0 : 1
        state.isPrivate = mode == .dark
        let view = PickerView(model: model, selection: state, choose: { _ in }, cancel: {}, settings: { _ in })
        let host = NSHostingView(rootView: view.environment(\.displayScale, 2))
        let size = host.fittingSize
        #expect(size.width == 430)
        #expect((180...215).contains(size.height))
        if let output {
            let folder = URL(fileURLWithPath: output, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try capture(host, size: size, to: folder.appending(path: "chooser-\(mode.rawValue).png"))
        }
    }
}

// Opt-in snapshots use a temporary configuration and a public link.
private final class SnapshotWindow: NSWindow {
    override var backingScaleFactor: CGFloat { 2 }
}

@MainActor private func capture(_ view: NSView, size: NSSize, to url: URL) throws {
    let window = SnapshotWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless,
                                backing: .buffered, defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.contentView = view
    window.setContentSize(size)
    view.layoutSubtreeIfNeeded()
    window.displayIfNeeded()
    let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
        pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    bitmap.size = size
    view.cacheDisplay(in: view.bounds, to: bitmap)
    // Keep image, color and scale chunks. AppKit also emits EXIF by default.
    let png = try #require(bitmap.representation(using: .png, properties: [:]))
    var output = Data(png.prefix(8))
    var offset = 8
    while offset + 12 <= png.count {
        let length = png[offset..<(offset + 4)].reduce(0) { $0 * 256 + Int($1) }
        let end = offset + 12 + length
        guard end <= png.count else { throw CocoaError(.fileReadCorruptFile) }
        let type = String(decoding: png[(offset + 4)..<(offset + 8)], as: UTF8.self)
        if ["IHDR", "PLTE", "IDAT", "IEND", "sRGB", "gAMA", "pHYs", "tRNS"].contains(type) {
            output.append(png[offset..<end])
        }
        offset = end
    }
    try output.write(to: url, options: .atomic)
}
