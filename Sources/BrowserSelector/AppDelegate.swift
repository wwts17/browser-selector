import AppKit
import SelectorCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private lazy var model = AppModel()
    private var queue = LinkQueue()
    private var session = AppSession()
    private var mainWindow: MainWindow?
    private var guideWindow: GuideWindow?
    private var picker: PickerWindow?
    private var selection: Selection?
    private var launched = false
    private var exitTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Apply preferences before creating any windows, including links-only launches.
        let model = self.model
        NSApp.appearance = model.appearance.native
        installMenu()
        model.languageChanged = { [weak self] in
            self?.installMenu()
            self?.picker?.title = tr("Choose Browser")
            self?.guideWindow?.title = tr("Browser Selector Help")
            self?.resizePicker()
        }
        model.bookmarks.openLink = { [weak self] link, ask in
            guard let self else { return }
            self.queue.add(link, ask: ask)
            self.resumeQueue()
        }
        launched = true
        if session.mode == .linksOnly || queue.count > 0 {
            advance()
        } else {
            // Some open events arrive just after didFinishLaunching. Give them
            // a chance to select links-only mode before creating any windows.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self, self.session.mode == .starting else { return }
                if self.showMain() { self.offerDefaultSetup() }
            }
        }
    }

    // Only an explicit desktop launch can offer setup, never a link or file event.
    private func offerDefaultSetup() {
        let defaults = UserDefaults.standard
        let key = "didOfferDefaultSetup"
        guard let mainWindow, !model.loadFailed, !defaults.bool(forKey: key),
              Handler.allCases.allSatisfy({ model.handlers[$0] != nil }) else { return }
        defaults.set(true, forKey: key)
        guard model.configuration.previousHandlers.isEmpty,
              !Handler.allCases.contains(where: { model.isSelector($0) }) else { return }
        let prompt = NSAlert()
        prompt.messageText = tr("Set BrowserSelector as the default for web links and HTML files?")
        prompt.addButton(withTitle: tr("Set as Default"))
        prompt.addButton(withTitle: tr("Cancel"))
        prompt.beginSheetModal(for: mainWindow) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            Task { await self?.model.changeDefaults(Handler.allCases, restore: false) }
        }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMain()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        session.receiveLinks()
        exitTask?.cancel()
        queue.add(urls.compactMap { OpenRequest($0) })
        resumeQueue()
    }

    private func resumeQueue() {
        selection?.count = queue.count
        if let picker, !picker.isVisible, mainWindow?.attachedSheet == nil {
            picker.present()
        }
        if launched { advance() }
    }

    private func advance() {
        switch queue.next(model.configuration) {
        case .idle: exitIfIdle()
        case .busy: break
        case .open(let link, let target): forward(link, to: target, remember: false)
        case .show(let link): showPicker(link)
        }
    }

    private func forward(_ link: OpenRequest, to target: Target, remember: Bool) {
        let bookmarkID = queue.bookmarkID
        Task {
            do {
                try await model.open(link, in: target)
            } catch {
                guard let original = queue.failed() else { return }
                showPicker(original, warning: error, isPrivate: target.isPrivate)
                return
            }
            if remember, let host = link.host {
                do {
                    if let bookmarkID { try model.bookmarks.remember(target, id: bookmarkID, url: link.url) }
                    else { try model.update { $0.remember(host: host, target: target) } }
                }
                catch {
                    let alert = NSAlert()
                    alert.messageText = tr("Browser opened, but the preference could not be saved.")
                    alert.informativeText = explanation(error)
                    alert.runModal()
                }
            }
            queue.finish()
            advance()
        }
    }

    private func showPicker(_ link: OpenRequest, warning: Error? = nil, isPrivate: Bool = false) {
        model.refresh()
        let state = Selection(link: link, count: queue.count, warning: warning,
                              bookmarkID: queue.bookmarkID, bookmarkTitle: queue.bookmarkTitle)
        state.isPrivate = isPrivate
        state.ensureFocus(in: model.browsers)
        selection = state
        let window = PickerWindow()
        picker = window
        let view = PickerView(model: model, selection: state,
            choose: { [weak self] index in self?.choose(index) },
            cancel: { [weak self] in self?.cancel() },
            settings: { [weak self] page in self?.showMain(page) })
        let host = NSHostingView(rootView: view)
        window.contentView = host
        window.onCancel = { [weak self] in self?.cancel() }
        window.onNumber = { [weak self] in self?.choose($0) }
        window.onKey = { [weak self] in self?.handlePickerKey($0) ?? false }
        window.present()
    }

    private func choose(_ index: Int) {
        guard let state = selection, model.browsers.indices.contains(index) else { return }
        let browser = model.browsers[index]
        guard !state.isPrivate || browser.chromium != nil, queue.choose() else { return }
        let target = Target(browserID: browser.id, profile: state.profiles[browser.id], isPrivate: state.isPrivate)
        hidePicker()
        forward(state.link, to: target, remember: state.remember)
    }

    private func cancel() {
        guard selection != nil else { return }
        hidePicker()
        queue.finish()
        advance()
    }

    private func hidePicker() {
        picker?.orderOut(nil)
        picker = nil
        selection = nil
    }

    private func handlePickerKey(_ event: NSEvent) -> Bool {
        guard let state = selection, state.draft == nil else { return false }
        let flags = event.modifierFlags.intersection([.control, .option, .command, .shift])
        if state.canBookmark, flags == .command, event.charactersIgnoringModifiers?.lowercased() == "d" {
            if !event.isARepeat { state.addBookmark(model) }
            return true
        }
        guard flags.isEmpty else { return false }
        switch event.keyCode {
        case 36, 76:
            if !event.isARepeat { choose(state.focus) }
        case 123, 124, 125, 126:
            state.move(event.keyCode, browsers: model.browsers)
        default: return false
        }
        return true
    }

    private func resizePicker() {
        DispatchQueue.main.async { [weak self] in
            guard let picker = self?.picker, let host = picker.contentView else { return }
            picker.setContentSize(host.fittingSize)
        }
    }

    // A nil page means "bring forward", including any in-progress sheet.
    @discardableResult
    private func showMain(_ page: SettingsPage? = nil, search: Bool = false) -> Bool {
        exitTask?.cancel()
        if let modal = NSApp.modalWindow ?? picker?.attachedSheet {
            modal.makeKeyAndOrderFront(nil)
            return false
        }
        session.showMain()
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        if NSApp.isHidden { NSApp.unhide(nil) }
        picker?.orderOut(nil)
        if let sheet = mainWindow?.attachedSheet {
            mainWindow?.makeKeyAndOrderFront(nil)
            sheet.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return false
        }
        if mainWindow?.isVisible != true { model.refresh() }
        if let window = mainWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            if let page {
                window.makeFirstResponder(nil)
                model.navigate(page, search: search)
            }
        } else {
            model.navigate(page ?? .bookmarks, search: search)
            let window = MainWindow(model: model)
            window.delegate = self
            mainWindow = window
            window.makeKeyAndOrderFront(nil)
        }
        NSApp.activate()
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { !model.changingDefaults && !model.bookmarks.importing }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === mainWindow else { return }
        // Keep the window's content, search field and scroll position for Dock reopen.
        if let picker, !picker.isVisible { picker.present() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if mainWindow != nil { model.refreshHandlers() }
    }

    private func exitIfIdle() {
        guard session.canExitAutomatically(pending: queue.count) else { return }
        exitTask?.cancel()
        // Leave a brief window for bursts of open events sent by a single source.
        exitTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, let self, self.session.canExitAutomatically(pending: self.queue.count) else { return }
            NSApp.terminate(nil)
        }
    }

    var visiblePage: SettingsPage? {
        mainWindow?.isVisible == true ? model.page : nil
    }

    func canPerform(_ command: MenuCommand) -> Bool {
        guard NSApp.modalWindow == nil, picker?.attachedSheet == nil else { return false }
        if command == .close, picker?.isKeyWindow == true { return true }
        guard mainWindow?.attachedSheet == nil else { return false }
        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.hasMarkedText() { return false }
        let store = model.bookmarks
        switch command {
        case .close:
            return NSApp.keyWindow != nil
        case .saveLink:
            guard let picker, picker.isKeyWindow, let selection else { return false }
            return selection.canBookmark
        case .showPicker:
            return picker != nil
        case .showMain, .page, .guide, .shortcuts:
            return true
        case .search, .addBookmark, .newFolder, .importBookmarks:
            return !store.loadingFailed && !store.importing
        case .open, .openWith, .edit, .rename, .move, .delete:
            guard let mainWindow, mainWindow.isKeyWindow, model.page == .bookmarks,
                  model.sidebarFocus == nil, mainWindow.firstResponder === store.outline,
                  let item = store.current else { return false }
            return command != .openWith || item.bookmark != nil
        }
    }

    func perform(_ command: MenuCommand) {
        let store = model.bookmarks
        switch command {
        case .showMain: showMain()
        case .page(let page): showMain(page)
        case .search: showMain(.bookmarks, search: true)
        case .addBookmark, .newFolder:
            guard showMain(.bookmarks), !store.loadingFailed else { return }
            store.editing = BookmarkDraft(folder: command == .newFolder, parent: store.destination)
        case .importBookmarks:
            if showMain(.bookmarks) { store.chooseImport() }
        case .saveLink: selection?.addBookmark(model)
        case .showPicker: picker?.present()
        case .open, .openWith: store.open(ask: command == .openWith)
        case .edit: store.edit(.edit)
        case .rename: store.edit(.rename)
        case .move: store.edit(.move)
        case .delete: store.removing = store.current
        case .close:
            if let picker, picker.isKeyWindow { cancel() }
            else { NSApp.keyWindow?.performClose(nil) }
        case .guide, .shortcuts:
            let window = guideWindow ?? GuideWindow()
            guideWindow = window
            window.show(shortcuts: command == .shortcuts)
        }
    }
}

private final class PickerWindow: NSWindow {
    var onCancel: (() -> Void)?
    var onNumber: ((Int) -> Void)?
    var onKey: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        title = tr("Choose Browser")
    }

    func present() {
        // Browser and profile availability can change while settings are open.
        if let contentView { setContentSize(contentView.fittingSize) }
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            setFrameOrigin(NSPoint(x: round(visible.midX - frame.width / 2), y: round(visible.midY - frame.height / 2)))
        }
        if NSApp.isHidden { NSApp.unhide(nil) }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }

    override func cancelOperation(_ sender: Any?) { onCancel?() }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, isKeyWindow, attachedSheet == nil, onKey?(event) == true { return }
        super.sendEvent(event)
    }

    override func keyDown(with event: NSEvent) {
        guard isKeyWindow, attachedSheet == nil else { super.keyDown(with: event); return }
        if event.keyCode == 53 {
            if !event.isARepeat { onCancel?() }
            return
        }
        if let text = event.charactersIgnoringModifiers, let digit = Int(text), (1...9).contains(digit),
           event.modifierFlags.intersection([.control, .option, .command, .shift]).isEmpty {
            if !event.isARepeat { onNumber?(digit - 1) }
            return
        }
        super.keyDown(with: event)
    }
}
