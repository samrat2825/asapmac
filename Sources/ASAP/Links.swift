import Foundation

/// The feedback form and the usage signals, kept free of any package so the tests can reach them.
enum Feedback {
    /// The form's address with the two versions added, or nil when no form is set. Nothing else about the Mac goes in it.
    static func url(_ form: String, app: String, macOS: String) -> URL? {
        guard var parts = URLComponents(string: form), parts.scheme == "https", parts.host != nil else { return nil }
        parts.queryItems = (parts.queryItems ?? []) + [URLQueryItem(name: "app_version", value: app), URLQueryItem(name: "macos_version", value: macOS)]
        return parts.url
    }
}

enum Usage {
    /// The name a feature is counted under. Which app, folder or snippet a button opens is never part of it.
    static func name(_ action: ActionSpec) -> String {
        switch action {
        case .openApp: "openApp"
        case .openFolder: "openFolder"
        case .snippet: "snippet"
        case .widget: "widget"   // never its name
        default: String(describing: action)
        }
    }
}
