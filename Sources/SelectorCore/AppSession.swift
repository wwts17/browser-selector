/// Only an explicit visit to the main window makes this process a desktop app.
/// Closing that window or receiving more links never reverses the choice.
package struct AppSession {
    package enum Mode { case starting, linksOnly, desktop }
    package private(set) var mode: Mode = .starting

    package init() {}

    package mutating func receiveLinks() {
        if mode == .starting { mode = .linksOnly }
    }

    package mutating func showMain() {
        mode = .desktop
    }

    package func canExitAutomatically(pending: Int) -> Bool {
        mode == .linksOnly && pending == 0
    }
}
