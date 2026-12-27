import Foundation

/// A countdown against the clock, so it stays right through sleep and missed ticks.
struct Countdown {
    let length: TimeInterval
    private(set) var end: Date?          // nil while paused
    private var left: TimeInterval       // what remained when paused

    init(length: TimeInterval, now: Date) {
        self.length = length
        left = length
        end = now.addingTimeInterval(length)
    }

    func remaining(at now: Date) -> TimeInterval { max(0, end?.timeIntervalSince(now) ?? left) }

    mutating func togglePause(at now: Date) {
        if end == nil { end = now.addingTimeInterval(left) } else { left = remaining(at: now); end = nil }
    }

    /// 13:12, or 1:05:00 past an hour. A started second counts, so it opens on the full length.
    static func text(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }
}
