import AppKit
import Sparkle
import TelemetryDeck

/// Updates (Sparkle), usage counts (TelemetryDeck) and the feedback form. Each stays off until its value is set in Info.plist.
/// The only file that imports packages: the tests and mockups leave it out.
final class Services: NSObject {
    private let updater: SPUStandardUpdaterController?
    private var counting = false

    private static func info(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
    private static var version: String { info("CFBundleShortVersionString") }
    private var appID: String { Self.info("ASAPTelemetryDeckAppID") }

    override init() {
        // A development build (made without a release tag) must not be replaced by the latest release.
        updater = Self.info("SUPublicEDKey").isEmpty || !Self.info("ASAPRelease").hasPrefix("yes")
            ? nil : SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        super.init()
    }

    private var form: URL? { Self.form(Self.info("ASAPFeedbackURL")) }

    /// A form's address with the app and macOS versions added.
    static func form(_ address: String) -> URL? {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return Feedback.url(address, app: version, macOS: "\(v.majorVersion).\(v.minorVersion)")
    }

    func addItems(to menu: NSMenu) {
        if updater != nil { menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self }
        if form != nil { menu.addItem(withTitle: "Send Feedback…", action: #selector(sendFeedback), keyEquivalent: "").target = self }
    }

    /// For the Settings sidebar; nil when no form is set.
    var feedback: (() -> Void)? {
        form.map { url in { _ = NSWorkspace.shared.open(url) } }
    }

    private static let what = "Sends which ASAP features you open, whether the permission is granted, the app and macOS versions, your Mac model, "
        + "screen size, language, region and time zone, and how often ASAP is used, under a random ID. Never keys, cards, contacts, files or app names."

    private var sharing: Bool { UserDefaults.standard.bool(forKey: "usage.share") }

    /// Call once at launch. Asks the first time, unless the welcome window will, and sends nothing without a yes.
    func start(ask: Bool) {
        guard !appID.isEmpty else { return }
        if ask && UserDefaults.standard.object(forKey: "usage.share") == nil {
            let alert = NSAlert()
            alert.messageText = "Share anonymous usage?"
            alert.informativeText = Self.what + " You can change this in ASAP's Settings."
            alert.addButton(withTitle: "Don’t Share")
            alert.addButton(withTitle: "Share")
            NSApp.activate(ignoringOtherApps: true)
            UserDefaults.standard.set(alert.runModal() == .alertSecondButtonReturn, forKey: "usage.share")
        }
        if sharing { begin() }
    }

    private func begin() {
        counting = true
        TelemetryDeck.initialize(config: .init(appID: appID))
        TelemetryDeck.signal("permission", parameters: ["granted": AXIsProcessTrusted() ? "yes" : "no"])
    }

    func opened(_ action: ActionSpec) {
        if counting { TelemetryDeck.signal("feature.opened", parameters: ["feature": Usage.name(action)]) }
    }

    var usage: UsageSwitch? {
        appID.isEmpty ? nil : UsageSwitch(isOn: { [weak self] in self?.sharing ?? false }, note: Self.what) { [weak self] in self?.share($0) }
    }

    private func share(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "usage.share")
        if on { if !counting { begin() } } else if counting { counting = false; TelemetryDeck.terminate() }
    }

    @objc private func sendFeedback() { if let form { NSWorkspace.shared.open(form) } }

    @objc private func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)   // a menu bar app is never frontmost on its own
        updater?.checkForUpdates(nil)
    }
}
