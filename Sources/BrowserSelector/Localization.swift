import Foundation
import Observation
import SelectorCore

@MainActor @Observable
final class AppLanguage {
    static let shared = AppLanguage()
    private(set) var code = "zh-Hans"
    private(set) var strings: Bundle?

    func select(_ code: String?) {
        self.code = code == "en" ? "en" : "zh-Hans"
        strings = Bundle.main.url(forResource: self.code, withExtension: "lproj").flatMap(Bundle.init(url:))
    }
}

@MainActor
func tr(_ key: String, _ arguments: CVarArg...) -> String {
    let format = AppLanguage.shared.strings?.localizedString(forKey: key, value: key, table: nil) ?? key
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

@MainActor
func explanation(_ error: Error) -> String {
    if let failure = error as? BookmarkLibrary.Failure {
        switch failure {
        case .invalidAddress: return tr("Enter an HTTP or HTTPS address without account credentials.")
        case .missingTitle: return tr("Enter a name.")
        case .invalidFolder: return tr("Choose another folder.")
        case .duplicateFolder: return tr("This folder already contains a folder with that name.")
        case .duplicateLink: return tr("This address is already in this folder.")
        case .missingItem: return tr("The bookmark has changed or was deleted.")
        case .invalidFile: return tr("Could not read the bookmark file.")
        }
    }
    if let failure = error as? Target.LaunchError {
        switch failure {
        case .unsupportedMode: return tr("This browser does not support the selected mode.")
        case .missingProfile: return tr("The selected profile is unavailable. Choose another profile.")
        case .unavailable: return tr("The selected browser is unavailable. Choose another browser.")
        case .privateModeDisabled: return tr("Private browsing is disabled by browser policy.")
        }
    }
    if let failure = error as? DefaultChange.Failure {
        switch failure {
        case .unknownDefault: return tr("The current default is unknown. Use System Settings or Finder.")
        case .noBackup: return tr("The previous app is unavailable. Use System Settings or Finder.")
        }
    }
    return error.localizedDescription
}
