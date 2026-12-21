import Foundation

package enum Handler: String, CaseIterable, Sendable {
    case https, http, html
}

/// macOS can change both web schemes and HTML in a single confirmation. Take a snapshot
/// of all affected handlers before asking Launch Services to change any of them.
package struct DefaultChange {
    package private(set) var originals: [String: String] = [:]
    package private(set) var requested: [(handler: Handler, bundleID: String)] = []

    package enum Failure: Error {
        case unknownDefault, noBackup
    }

    package init(_ types: [Handler], selector: String, current: [Handler: String],
                 backup: [String: String], restore: Bool) throws {
        for type in types {
            guard let id = current[type] else { throw Failure.unknownDefault }
            if restore {
                guard id == selector else { continue }
                guard let previous = backup[type.rawValue], previous != selector else { throw Failure.noBackup }
                requested.append((type, previous))
            } else if id != selector {
                originals[type.rawValue] = id
                requested.append((type, selector))
            }
        }
        if !restore, requested.contains(where: { $0.handler == .https || $0.handler == .http }),
           let html = current[.html], html != selector {
            originals[Handler.html.rawValue] = html
        }
    }
}
