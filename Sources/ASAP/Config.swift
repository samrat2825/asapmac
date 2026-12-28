import AppKit
import Observation

/// Everything the user can change. Saved as JSON in ~/Library/Application Support/MacPad/config.json.
struct Config: Codable {
    var holdKey = HoldCombo.standard
    var scale: Double = 1          // pad size, 0.6...1.6
    var opacity: Double = 0.5      // pad background
    var placement: Placement = .center
    var gestures: [Gesture] = [Gesture.s]
    var addedShutDown: Bool?   // S was offered to configs saved before it existed; deleting it must stick
    var snippets: [Snippet] = []

    enum Placement: String, Codable, CaseIterable { case left, center, right }
}

struct Snippet: Codable, Identifiable {
    var id = UUID()
    var title: String
    var text: String
}

/// A shape drawn in the middle of the pad. `samples` are the strokes the user drew when teaching it.
struct Gesture: Codable, Identifiable {
    var id = UUID()
    var name: String
    var action: ActionSpec
    var samples: [[CGPoint]]

    static let z = Gesture(name: "Z", action: .undo, samples: [[CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0)]])

    static let s = Gesture(name: "S", action: .shutDown, samples: [[(1.0, 0.85), (0.75, 1), (0.4, 1), (0.1, 0.85), (0.05, 0.7), (0.2, 0.57), (0.5, 0.5), (0.8, 0.43), (0.95, 0.3), (0.9, 0.15), (0.6, 0), (0.25, 0), (0, 0.15)].map { CGPoint(x: $0.0, y: $0.1) }])
}

enum ActionSpec: Codable, Hashable {
    case playPause, next, previous, screenDraw, presenterNotes, miniGames, mirror, musicCards, timer
    case breathe, speed, contacts, aiLimits, cards, tasks, serverMonitor, pickColor, chat
    case undo, redo, copy, paste, selectAll, screenshot, spotlight, newTab, closeTab, lockScreen, missionControl
    case snippet(UUID)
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
        case .tasks: "pad-tasks"; case .serverMonitor: "pad-servers"; case .pickColor: "pad-color-picker"; case .chat: "pad-chat"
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
        let fixed: [ActionSpec] = [.playPause, .next, .previous, .screenDraw, .presenterNotes, .miniGames, .mirror, .musicCards, .timer, .breathe, .speed, .contacts, .cards, .aiLimits, .tasks, .serverMonitor, .pickColor, .chat, .undo, .redo, .copy, .paste, .selectAll, .screenshot, .spotlight, .newTab, .closeTab, .lockScreen, .missionControl, .shutDown]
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
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "MacPad")   // the pre-rename name, as in the Keychain services: changing it loses saved data
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "config.json")
    }()

    private init() {
        config = (try? JSONDecoder().decode(Config.self, from: Data(contentsOf: Store.url))) ?? Config()
        if config.addedShutDown == nil {
            if !config.gestures.contains(where: { $0.action == .shutDown }) { config.gestures.append(.s) }
            config.addedShutDown = true
        }
        // Z → Undo used to be built in. Only that exact one goes: a Z the user taught has its own strokes.
        config.gestures.removeAll { $0.action == .undo && $0.samples == Gesture.z.samples }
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
