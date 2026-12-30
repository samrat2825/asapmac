import Foundation

/// Two fingers tapped together play or pause. Music owns a pair until both fingers lift.
/// Moving them is a scroll of the shelf, not a song change.
struct MusicSwipe {
    private var start: [CGPoint] = []
    private var began = 0.0
    private var tap = false
    var claimed: Bool { !start.isEmpty }

    /// True when the pair just lifted as a tap.
    mutating func feed(_ points: [CGPoint], time: Double) -> Bool {
        if !claimed {
            guard points.count == 2 else { return false }
            start = points
            began = time
            tap = true
            return false
        }
        if points.isEmpty {
            defer { self = MusicSwipe() }
            return tap && time - began <= 0.3
        }
        if points.count > 2 || (points.count == 2 && zip(points, start).contains { hypot($0.x - $1.x, $0.y - $1.y) > 0.035 }) { tap = false }
        return false
    }
}

/// Two quick touches on the same button, without pressing the trackpad down.
struct DoubleTap {
    private var last: (action: ActionSpec, time: Double)?

    /// A finger lifted off a button: `held` is how long it was down, `travel` how far it went. True on the second tap.
    mutating func lift(_ action: ActionSpec, held: Double, travel: Double, time: Double) -> Bool {
        guard held < 0.25, travel < 0.03 else { last = nil; return false }
        if let last, last.action == action, time - last.time < 0.4 { self.last = nil; return true }
        last = (action, time)
        return false
    }
}

enum SwipeWay: String, Codable, CaseIterable { case up, down, left, right }

/// Two fingers swiped across the gesture trackpad. The answer comes when they have lifted,
/// so the rest of the swipe does not land in whatever it opened.
struct FingerSwipe {
    private var from: CGPoint?
    private var way: SwipeWay?
    private var spoiled = false
    var claimed: Bool { from != nil }

    mutating func feed(_ points: [CGPoint]) -> SwipeWay? {
        if points.isEmpty {
            defer { self = FingerSwipe() }
            return spoiled ? nil : way
        }
        if points.count > 2 { spoiled = true; from = from ?? .zero }   // three and four fingers are macOS's own
        guard points.count == 2 else { return nil }
        let at = CGPoint(x: (points[0].x + points[1].x) / 2, y: (points[0].y + points[1].y) / 2)
        guard let from else { self.from = at; return nil }
        let dx = at.x - from.x, dy = at.y - from.y   // y up
        if max(abs(dx), abs(dy)) > 0.15 { way = abs(dx) > abs(dy) ? (dx < 0 ? .left : .right) : (dy < 0 ? .down : .up) }
        return nil
    }
}
