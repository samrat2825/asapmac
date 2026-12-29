import CoreGraphics

enum Dial { case brightness, volume }

enum Kind: Equatable { case button(ActionSpec), slider(Dial), pad }

/// A region of the trackpad and the tile that stands for it on screen.
/// `rect` is in normalized trackpad coordinates: x 0...1 left to right, y 0...1 bottom to top. The rects leave no gaps.
/// `frame` is where the tile is drawn, in points of `Layout.size`, y down.
struct Zone {
    let title: String
    let symbol: String
    let kind: Kind
    let rect: CGRect
    let frame: CGRect

    var isVertical: Bool { rect.height > rect.width }
    var id: String { "\(kind)" }
}

enum TimerChoice: Equatable { case start(Int), less, more }

enum Layout {
    /// The default button row inside the pad.
    static let defaultRow: [ActionSpec] = [.previous, .playPause, .next, .screenDraw]
    static var row: [ActionSpec] {
        guard let saved = Store.shared.config.buttonRow, !saved.isEmpty else { return defaultRow }
        return saved
    }

    static let zoom = 0.7       // Figma's sizes are too large on a real screen: the pad and the cards are drawn at this
    static let size = CGSize(width: 587, height: 484)                       // shelf, gap and pad, as drawn in Figma
    static let box = CGRect(x: 0, y: 101, width: 587, height: 383)          // the dashed pad
    static let edge = 96.0 / 587                                            // width of the side sliders
    static let shelfY = 1 - 95.0 / 484                                      // the shelf is above this
    static let rowY = 1 - 206.0 / 484                                       // the layout's buttons are between this and the shelf
    static let perPage = 4   // buttons on screen at once; the rest are a two-finger swipe away

    static var widgets: [ActionSpec] = []   // the user's own, after the built-in ones
    static var chatAvailable = Assistant.available   // asked again each time the pad comes up
    static var shelf: [ActionSpec] {
        orderedShelf(order: Store.shared.config.shelfOrder, hidden: Store.shared.config.hiddenShelf)
    }
    static let builtIn: [ActionSpec] = [.timer, .musicCards, .mirror, .miniGames, .presenterNotes, .screenshot, .cards, .breathe, .speed, .contacts, .aiLimits, .tasks, .serverMonitor, .pickColor, .chat]

    /// All built-in tiles in the user's saved order (new ones appended), minus unavailable/hidden, followed by widgets.
    static func fullShelfOrder(order: [ActionSpec]?, builtIn: [ActionSpec] = builtIn) -> [ActionSpec] {
        var result: [ActionSpec] = []
        for item in (order ?? []) where builtIn.contains(item) && !result.contains(item) { result.append(item) }
        for item in builtIn where !result.contains(item) { result.append(item) }
        return result
    }

    static func orderedShelf(order: [ActionSpec]?, hidden: [ActionSpec]?, builtIn: [ActionSpec] = builtIn, chatAvailable: Bool = chatAvailable, widgets: [ActionSpec] = widgets) -> [ActionSpec] {
        let hiddenSet = Set(hidden ?? [])
        return fullShelfOrder(order: order, builtIn: builtIn).filter { ($0 != .chat || chatAvailable) && !hiddenSet.contains($0) } + widgets
    }
    // Five and a half tiles across: the cut one says there is more to scroll to.
    static let shelfTile = 98.5, shelfPitch = 107.5
    static var maxShelfScroll: Double { max(Double(shelf.count) * shelfPitch - (shelfPitch - shelfTile) - Double(size.width), 0) }
    static let presets = [15, 25, 40]   // minutes on the timer's list, followed by a row for any other length

    static func pages(_ count: Int) -> Int { max(1, (count + perPage - 1) / perPage) }

    /// Sliders on the edges, the layout's buttons along the top, a draw pad in the middle, and the shelf above them all.
    static func zones(buttons all: [ActionSpec], page: Int = 0, shelfScroll: Double = 0) -> [Zone] {
        let buttons = Array(all.dropFirst(page * perPage).prefix(perPage))
        // Later pages keep the slot width of a full page.
        let n = all.count > perPage ? perPage : max(all.count, 1)
        let w = (1 - 2 * edge) / Double(n), slot = 396.0 / Double(n)
        let sliders = [
            Zone(title: "Brightness", symbol: "sun.max", kind: .slider(.brightness),
                 rect: CGRect(x: 0, y: 0, width: edge, height: shelfY), frame: CGRect(x: 12, y: 113, width: 80, height: 359)),
            Zone(title: "Volume", symbol: "speaker.wave.2", kind: .slider(.volume),
                 rect: CGRect(x: 1 - edge, y: 0, width: edge, height: shelfY), frame: CGRect(x: 495, y: 113, width: 80, height: 359)),
        ]
        // Only the tiles in view; a tile's share of the trackpad is the part of it that shows, gaps included.
        let top: [Zone] = shelf.enumerated().compactMap { i, a in
            let x = Double(i) * shelfPitch - shelfScroll, width = Double(size.width), half = (shelfPitch - shelfTile) / 2
            guard x < width, x + shelfTile > 0 else { return nil }
            // The outermost tiles in view also take the slivers of gap at the ends, so no spot is dead.
            let from = x - shelfPitch + shelfTile > 0 ? x - half : 0, to = x + shelfPitch < width ? x - half + shelfPitch : width
            return Zone(title: a.title, symbol: a.symbol, kind: .button(a),
                        rect: CGRect(x: from / width, y: shelfY, width: (to - from) / width, height: 1 - shelfY), frame: CGRect(x: x, y: 0, width: shelfTile, height: 89))
        }
        let row: [Zone] = buttons.enumerated().map { i, a in
            Zone(title: a.title, symbol: a.symbol, kind: .button(a),
                 rect: CGRect(x: edge + Double(i) * w, y: rowY, width: w, height: shelfY - rowY), frame: CGRect(x: 100 + Double(i) * slot, y: 113, width: slot - 9, height: 89))
        }
        let draw = Zone(title: "", symbol: "", kind: .pad, rect: CGRect(x: edge, y: 0, width: 1 - 2 * edge, height: rowY), frame: CGRect(x: 100, y: 210, width: 387, height: 262))
        return sliders + top + row + [draw]
    }

    static func zone(in zones: [Zone], at p: CGPoint) -> Int {
        // CGRect.contains excludes the far edge, so a finger at x == 1 would fall through
        let q = CGPoint(x: min(max(p.x, 0), 0.999), y: min(max(p.y, 0), 0.999))
        return zones.firstIndex { $0.rect.contains(q) } ?? zones.count - 1
    }

    /// What a trackpad click opens: the button under the one finger that is on a button, however it got there.
    /// Fingers on the draw pad (a resting thumb) do not count, and one that landed on a slider stays a slider.
    static func clicked(in zones: [Zone], fingers: [(landed: Int, at: CGPoint)]) -> Int? {
        let hits = fingers.compactMap { f -> Int? in
            if case .slider = zones[f.landed].kind { return nil }
            let z = zone(in: zones, at: f.at)
            if case .button = zones[z].kind { return z }
            return nil
        }
        return hits.count == 1 ? hits[0] : nil
    }

    /// Position of the finger along the slider, 0...1. Vertical sliders run bottom to top.
    static func sliderValue(in zones: [Zone], at p: CGPoint, zone: Int) -> Double {
        let z = zones[zone], r = z.rect
        let v = z.isVertical ? (p.y - r.minY) / r.height : (p.x - r.minX) / r.width
        return min(1, max(0, v))
    }

    /// With the timer's list open, the trackpad is the list: its left half picks one of four rows, the right half nothing.
    /// The last row is "− time +" for any other length.
    static func timerChoice(at p: CGPoint, custom: Int) -> TimerChoice? {
        guard p.x < 0.5 else { return nil }
        let row = min(max(Int((1 - p.y) * 4), 0), 3)
        if row < 3 { return .start(presets[row]) }
        return p.x < 1.0 / 6 ? .less : p.x < 1.0 / 3 ? .start(custom) : .more
    }
}
