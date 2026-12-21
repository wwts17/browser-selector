import AppKit
import SwiftUI

/// Keep shortcuts scoped to this window. Editors, sheets and marked text own their keystrokes.
@MainActor
final class MainWindow: NSWindow {
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        super.init(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        contentMinSize = NSSize(width: 770, height: 470)
        isReleasedWhenClosed = false
        title = "Browser Selector"
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        isMovableByWindowBackground = true
        let host = NSHostingView(rootView: SettingsView(model: model))
        host.safeAreaRegions = []
        contentView = host
        setContentSize(NSSize(width: 900, height: 600))
        center()
        setFrameAutosaveName("BrowserSelectorMain")
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            model.sidebarFocus = nil
        }
        if event.type == .keyDown && attachedSheet == nil && isKeyWindow && handle(event) { return }
        super.sendEvent(event)
    }

    private func handle(_ event: NSEvent) -> Bool {
        let store = model.bookmarks
        let fieldEditor = firstResponder as? NSTextView
        if fieldEditor?.hasMarkedText() == true { return false }
        let search = fieldEditor != nil && fieldEditor === store.search?.currentEditor()
        if fieldEditor != nil && !search { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
        let code = event.keyCode
        if code == 48 && (flags.isEmpty || flags == .shift) {
            let reverse = flags == .shift
            if model.page == .bookmarks {
                if model.sidebarFocus != nil {
                    model.sidebarFocus = nil
                    if reverse { store.outline?.focusList() } else { store.search?.selectText(nil) }
                } else if search != reverse {
                    if search { store.outline?.focusList() } else { store.search?.selectText(nil) }
                } else {
                    makeFirstResponder(nil)
                    model.sidebarFocus = model.page
                }
            } else {
                if model.sidebarFocus != nil {
                    model.sidebarFocus = nil
                    if reverse { selectPreviousKeyView(nil) } else { selectNextKeyView(nil) }
                } else {
                    makeFirstResponder(nil)
                    model.sidebarFocus = model.page
                }
            }
            return true
        }
        if let focused = model.sidebarFocus, flags.isEmpty {
            let pages = SettingsPage.allCases
            switch code {
            case 125, 126:
                let delta = code == 125 ? 1 : -1
                model.sidebarFocus = pages[(focused.rawValue + delta + pages.count) % pages.count]
            case 36, 76, 124: model.navigate(focused)
            case 53: model.navigate(model.page)
            default: return false
            }
            return true
        }
        guard model.page == .bookmarks, !store.loadingFailed else { return false }
        if search {
            guard flags.isEmpty else { return false }
            switch code {
            case 53:
                store.query = ""
                store.outline?.focusList()
            case 125, 126: store.outline?.focusList()
            case 36, 76:
                if !event.isARepeat { store.outline?.focusList(); store.open() }
            default: return false
            }
            return true
        }
        guard model.sidebarFocus == nil else { return false }
        // Command shortcuts are native menu equivalents. Let AppKit dispatch
        // them through the responder chain, including Copy in text fields.
        let isReturn = code == 36 || code == 76
        if (flags.isEmpty && code == 120) || (flags == .shift && isReturn) {
            guard firstResponder === store.outline else { return false }
            if !event.isARepeat { store.edit(.rename) }
            return true
        }
        if (flags.isEmpty || flags == .option) && isReturn {
            if !event.isARepeat { store.open(ask: flags == .option) }
            return true
        }
        if flags.isEmpty && code == 53 && !store.query.isEmpty { store.query = ""; return true }
        if flags.isEmpty && (123...126).contains(code) && firstResponder !== store.outline {
            store.outline?.focusList()
        }
        return false
    }
}
