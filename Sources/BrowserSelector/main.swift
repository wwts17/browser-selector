import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// LaunchServices may be sending a URL. Stay out of the Dock until the
// delegate receives a request for the main window.
app.setActivationPolicy(.accessory)
app.run()
