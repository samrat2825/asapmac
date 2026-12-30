import AppKit
import Observation

/// Everything the user can change. Saved as JSON in ~/Library/Application Support/MacPad/config.json.
struct Config: Codable {
    var holdKey = HoldCombo.standard
    var gestureKey: HoldCombo?     // nil = HoldCombo.gestureStandard
    var gestureCombo: HoldCombo { gestureKey ?? .gestureStandard }
    var scale: Double = 1          // pad size, 0.6...1.6
    var opacity: Double = 0.5      // pad background
    var placement: Placement = .center
    var gestures: [Gesture] = Gesture.starters()
    var addedShutDown: Bool?   // legacy key kept so existing configs decode cleanly
    var addedStarters: Bool?   // starter shapes added once for existing configs; deleting them sticks
    var addedSwipes: Bool?     // the same for the two-finger swipes, which came later
    var snippets: [Snippet] = []
    var snippetShortcut: Shortcut?   // nil = Shortcut.snippets
    var settingsShortcut: Shortcut?  // nil = Shortcut.settings
    var shelfOrder: [ActionSpec]?    // nil = Layout.builtIn
    var hiddenShelf: [ActionSpec]?   // nil = []
    var buttonRow: [ActionSpec]?     // nil = Layout.defaultRow

    enum Placement: String, Codable, CaseIterable { case left, center, right }
}

/// A key with ⌥ or ⌃ (⌘ may join them), pressed anywhere. ⌘ alone is every app's own, ⌘V among them.
struct Shortcut: Codable, Equatable {
    var key: Int64          // the virtual key code
    var mods: UInt64        // CGEventFlags, only those in `mask`
    var title: String       // as shown, taken from the keyboard it was recorded on
    var sides: [HoldKey]?   // modifiers that must be on this side of the keyboard; nil = either

    static let mask: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
    static let snippets = right(key: 1, "S")
    static let settings = right(key: 43, ",")
    private static func right(key: Int64, _ name: String) -> Shortcut {
        Shortcut(key: key, mods: CGEventFlags([.maskCommand, .maskAlternate]).rawValue,
                 title: "Right ⌘ + Right ⌥ + \(name)", sides: [.rightCommand, .rightOption])
    }
    private static let taken: [Int64] = [2, 37]   // ⌃⌥D draws, ⌃⌥L locks

    func matches(_ code: Int64, _ flags: CGEventFlags) -> Bool {
        code == key && flags.intersection(Self.mask).rawValue == mods && (sides ?? []).allSatisfy { flags.rawValue & $0.bit != 0 }
    }

    /// The same key press would set off both.
    func clashes(with other: Shortcut) -> Bool { key == other.key && mods == other.mods }

    /// nil for what would get in the way of typing, or is spoken for.
    init?(key: Int64, flags: CGEventFlags, character: String) {
        let held = flags.intersection(Self.mask)
        guard !held.intersection([.maskControl, .maskAlternate]).isEmpty,
              let c = character.unicodeScalars.first, c.value >= 32, !(0xE000...0xF8FF).contains(c.value), c.value != 127,
              !(held == [.maskControl, .maskAlternate] && Self.taken.contains(key)) else { return nil }
        let symbols: [(CGEventFlags, String)] = [(.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘")]
        self.key = key
        mods = held.rawValue
        title = symbols.filter { held.contains($0.0) }.map(\.1).joined() + (c == " " ? "Space" : character.uppercased())
    }

    private init(key: Int64, mods: UInt64, title: String, sides: [HoldKey]) { self.key = key; self.mods = mods; self.title = title; self.sides = sides }
}

struct Snippet: Codable, Identifiable {
    var id = UUID()
    var title: String
    var text: String

    static func matching(_ query: String, in snippets: [Snippet]) -> [Snippet] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty ? snippets : snippets.filter { $0.title.localizedStandardContains(q) || $0.text.localizedStandardContains(q) }
    }
}

extension Config {
    /// A widget was renamed (`new`) or removed (nil): the shelf, the button row and the shapes follow.
    mutating func replaceWidget(_ old: String, with new: String?) {
        let was = ActionSpec.widget(old), now = new.map { ActionSpec.widget($0) }
        func follow(_ list: [ActionSpec]?) -> [ActionSpec]? { list.map { $0.compactMap { $0 == was ? now : $0 } } }
        shelfOrder = follow(shelfOrder)
        hiddenShelf = follow(hiddenShelf)
        if let now { for i in gestures.indices where gestures[i].action == was { gestures[i].action = now } }
        else { gestures.removeAll { $0.action == was } }
        if var row = buttonRow, let i = row.firstIndex(of: was), let next = now ?? Layout.defaultRow.first(where: { !row.contains($0) }) {
            row[i] = next
            buttonRow = row
        }
    }

    /// The shapes and button-row slots that run a snippet, as named in the warning before it is deleted.
    func uses(ofSnippet id: UUID) -> [String] {
        gestures.filter { $0.action == .snippet(id) }.map { "the “\($0.name)” shape" }
            + (buttonRow ?? []).enumerated().filter { $0.element == .snippet(id) }.map { "button slot \($0.offset + 1)" }
    }

    /// The snippet goes with its shapes; its button slot takes a default button that is not already there.
    mutating func removeSnippet(_ id: UUID) {
        snippets.removeAll { $0.id == id }
        gestures.removeAll { $0.action == .snippet(id) }
        if var row = buttonRow, let i = row.firstIndex(of: .snippet(id)), let spare = Layout.defaultRow.first(where: { !row.contains($0) }) {
            row[i] = spare
            buttonRow = row
        }
    }
}

/// A shape drawn in the middle of the pad. `samples` are the strokes the user drew when teaching it.
struct Gesture: Codable, Identifiable {
    var id = UUID()
    var name: String
    var action: ActionSpec
    var samples: [[CGPoint]]
    var swipe: SwipeWay?   // two fingers swiped this way instead of a drawn shape; `samples` is then empty

    static let z = Gesture(name: "Z", action: .undo, samples: [[CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0)]])

    static let s = Gesture(name: "S", action: .screenDraw, samples: [[(1.0, 0.85), (0.75, 1), (0.4, 1), (0.1, 0.85), (0.05, 0.7), (0.2, 0.57), (0.5, 0.5), (0.8, 0.43), (0.95, 0.3), (0.9, 0.15), (0.6, 0), (0.25, 0), (0, 0.15)].map { CGPoint(x: $0.0, y: $0.1) }])

    private static let circle: [CGPoint] = (0...24).map { i in
        let a = Double.pi / 2 - Double(i) / 24.0 * 2.0 * Double.pi
        return CGPoint(x: 0.5 + 0.45 * cos(a), y: 0.5 + 0.45 * sin(a))
    }

    private static let check: [CGPoint] = [
        CGPoint(x: 0.08, y: 0.50), CGPoint(x: 0.22, y: 0.32), CGPoint(x: 0.36, y: 0.14),
        CGPoint(x: 0.64, y: 0.51), CGPoint(x: 0.92, y: 0.88),
    ]

    private static let triangle: [CGPoint] = [
        CGPoint(x: 0.5, y: 0.94), CGPoint(x: 0.92, y: 0.12), CGPoint(x: 0.08, y: 0.12), CGPoint(x: 0.5, y: 0.94),
    ]

    private static let arcC: [CGPoint] = (0...16).map { i in
        let a = Double.pi * 0.35 + Double(i) / 16.0 * (Double.pi * 1.3)
        return CGPoint(x: 0.55 + 0.45 * cos(a), y: 0.5 + 0.45 * sin(a))
    }

    private static func swipe(_ way: SwipeWay, _ app: String) -> Gesture {
        Gesture(name: "Two fingers \(way.rawValue)", action: .openApp(app), samples: [], swipe: way)
    }

    /// The shapes and swipes a new config starts with (distinct topologies under $1 rotation normalization).
    static func starters(chatAvailable: Bool = Assistant.available) -> [Gesture] {
        [
            Gesture(name: "S", action: .screenDraw, samples: s.samples),
            Gesture(name: "O", action: .mirror, samples: [circle]),
            Gesture(name: "✓", action: .tasks, samples: [check]),
            Gesture(name: "△", action: .timer, samples: [triangle]),
            Gesture(name: "C", action: .pickColor, samples: [arcC]),
            Gesture(name: "Z", action: chatAvailable ? .chat : .miniGames, samples: z.samples),
            swipe(.up, "com.apple.Safari"),
            swipe(.down, "com.apple.Notes"),
            swipe(.left, "com.apple.iCal"),
            swipe(.right, "com.apple.finder"),
        ]
    }
}

enum ActionSpec: Codable, Hashable {
    case playPause, next, previous, screenDraw, presenterNotes, miniGames, mirror, musicCards, timer
    case breathe, speed, contacts, aiLimits, cards, tasks, serverMonitor, pickColor, chat
    case undo, redo, copy, paste, selectAll, screenshot, spotlight, newTab, closeTab, lockScreen, missionControl
    case snippet(UUID)
    case snippets          // the searchable list on the pad
    case shutDown
    case widget(String)   // file name in the widgets folder; on the shelf only, never saved

    case openApp(String)   // bundle id
    case openFolder(String)   // path

    var title: String {
        switch self {
        case .playPause: "Play / Pause"; case .next: "Next"; case .previous: "Previous"; case .screenDraw: "Draw"
        case .presenterNotes: "Deck Notes"
        case .miniGames: "ASAP Run"
        case .mirror: "Mirror"
        case .musicCards: "Music Cards"
        case .timer: "Timer"
        case .breathe: "Breathing"
        case .speed: "Speed Test"
        case .serverMonitor: "My Servers"
        case .pickColor: "Color Picker"
        case .contacts: "Favorites"
        case .tasks: "My Tasks"
        case .snippets: "Snippets"
        case .chat: "ASAP Chat"
        case .cards: "Cards"
        case .aiLimits: "AI Limits"
        case .undo: "Undo"; case .redo: "Redo"; case .copy: "Copy"; case .paste: "Paste"; case .selectAll: "Select All"
        case .screenshot: "Screenshot"; case .spotlight: "Spotlight"; case .newTab: "New Tab"; case .closeTab: "Close Tab"
        case .lockScreen: "Lock Screen"; case .missionControl: "Mission Control"; case .shutDown: "Shut Down"
        case .snippet(let id): Store.shared.config.snippets.first { $0.id == id }?.title ?? "Snippet"
        case .openApp(let b): Store.appName(b)
        case .widget(let f): (f as NSString).deletingPathExtension
        case .openFolder(let p): URL(fileURLWithPath: p).lastPathComponent
        }
    }

    private static var icons: [String: NSImage] = [:]   // the pad redraws on every touch frame

    /// The app's own icon, for a button that opens one.
    var appIcon: NSImage? {
        guard case .openApp(let b) = self else { return nil }
        if let icon = Self.icons[b] { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        Self.icons[b] = icon
        return icon
    }

    var isWidget: Bool { if case .widget = self { true } else { false } }

    /// The actions drawn with their own icon instead of the SF Symbol.
    func icon(_ side: CGFloat) -> NSImage? { iconName.flatMap { Icons.template($0, side) } }

    /// The Figma trackpad's icon in Assets/icons, for the actions it draws.
    var iconName: String? {
        switch self {
        case .timer: "pad-timer"; case .musicCards: "pad-music-cards"; case .mirror: "pad-mirror"; case .miniGames: "pad-run"
        case .presenterNotes: "pad-notes"; case .screenshot: "pad-screenshot"; case .contacts: "pad-favorites"; case .aiLimits: "pad-ai-limits"
        case .tasks: "pad-tasks"; case .cards: "pad-cards"; case .serverMonitor: "pad-servers"; case .pickColor: "pad-color-picker"; case .chat: "pad-chat"
        case .previous: "pad-previous"; case .playPause: "pad-play"; case .next: "pad-next"; case .screenDraw: "pad-draw"
        default: nil
        }
    }

    var symbol: String {
        switch self {
        case .playPause: "playpause.fill"; case .next: "forward.fill"; case .previous: "backward.fill"; case .screenDraw: "pencil.tip.crop.circle"
        case .presenterNotes: "note.text"
        case .miniGames: "gamecontroller"
        case .mirror: "person.crop.square"
        case .musicCards: "music.note.list"
        case .timer: "alarm"
        case .breathe: "wind"
        case .speed: "gauge.with.dots.needle.67percent"
        case .serverMonitor: "server.rack"
        case .pickColor: "eyedropper"
        case .contacts: "person.2.fill"
        case .tasks: "checklist"
        case .snippets: "text.quote"
        case .chat: "bubble.left.and.bubble.right"
        case .cards: "creditcard.fill"
        case .aiLimits: "sparkles"
        case .undo: "arrow.uturn.backward"; case .redo: "arrow.uturn.forward"; case .copy: "doc.on.doc"; case .paste: "doc.on.clipboard"
        case .selectAll: "selection.pin.in.out"; case .screenshot: "camera.viewfinder"; case .spotlight: "magnifyingglass"
        case .newTab: "plus.rectangle"; case .closeTab: "xmark.rectangle"; case .lockScreen: "lock.fill"; case .missionControl: "rectangle.3.group"; case .shutDown: "power"
        case .snippet: "text.quote"; case .openApp: "app.fill"
        case .widget: "chart.xyaxis.line"
        case .openFolder: "folder.fill"
        }
    }

    /// Every action a button or gesture can be given, snippets and running apps included.
    static func palette() -> [ActionSpec] {
        let fixed: [ActionSpec] = [.playPause, .next, .previous, .screenDraw, .presenterNotes, .miniGames, .mirror, .musicCards, .timer, .breathe, .speed, .contacts, .cards, .aiLimits, .tasks, .snippets, .serverMonitor, .pickColor, .chat, .undo, .redo, .copy, .paste, .selectAll, .screenshot, .spotlight, .newTab, .closeTab, .lockScreen, .missionControl, .shutDown]
        let snippets = Store.shared.config.snippets.map { ActionSpec.snippet($0.id) }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier).sorted().map { ActionSpec.openApp($0) }
        let folders = Store.shared.config.gestures.map(\.action)
            .filter { if case .openFolder = $0 { true } else { false } }
        return fixed.filter { $0 != .chat || Assistant.available } + snippets + apps + Set(folders).sorted { $0.title < $1.title }
    }
}

@Observable final class Store {
    static let shared = Store()
    var config: Config { didSet { save(); onChange?() } }
    @ObservationIgnored var onChange: (() -> Void)?

    static let url: URL = {
        // Tests get a folder of their own: they must neither read nor rewrite the user's setup.
        let base = NSClassFromString("XCTestCase") == nil ? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            : FileManager.default.temporaryDirectory.appending(path: "asap-tests-\(ProcessInfo.processInfo.processIdentifier)")
        let dir = base.appending(path: "MacPad")   // the pre-rename name, as in the Keychain services: changing it loses saved data
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "config.json")
    }()

    private init() {
        config = (try? JSONDecoder().decode(Config.self, from: Data(contentsOf: Store.url))) ?? Config()
        if config.addedStarters == nil {
            // Once only, so a starter later rebound to these stays. User-taught shapes have their own strokes.
            config.gestures.removeAll { $0.action == .shutDown && $0.samples == Gesture.s.samples }
            config.gestures.removeAll { $0.action == .undo && $0.samples == Gesture.z.samples }
            for starter in Gesture.starters() where !config.gestures.contains(where: { $0.name == starter.name }) {
                config.gestures.append(starter)
            }
            config.addedStarters = true
        }
        if config.addedSwipes == nil {
            for starter in Gesture.starters() where starter.swipe != nil && !config.gestures.contains(where: { $0.swipe == starter.swipe }) {
                config.gestures.append(starter)
            }
            config.addedSwipes = true
        }
    }

    private func save() {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? enc.encode(config).write(to: Store.url)
    }

    static func appName(_ bundleId: String) -> String {
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId }), let n = app.localizedName { return n }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) { return url.deletingPathExtension().lastPathComponent }
        return bundleId
    }
}
