import CoreGraphics
import Foundation

struct Track: Equatable {
    var id: String          // spotify:track:…
    var title: String
    var artist: String
    var art: URL?
}

/// The songs around the current one. `position` only counts moves, so a card keeps its identity as it slides.
struct Reel {
    private(set) var past: [Track] = []     // oldest first
    private(set) var current: Track?
    var next: [Track] = []
    private(set) var position = 0

    /// Songs played before this app looked, oldest first. Only fills an empty past.
    mutating func seed(_ tracks: [Track]) {
        if past.isEmpty { past = tracks.filter { $0.id != current?.id } }
    }

    /// Spotify is now on `t`: one of the next songs, the one before, or something new.
    /// `skipped` is the way we last skipped (0 if we did not); `guessed` says the cards already moved there.
    mutating func move(to t: Track, skipped: Int = 0, guessed: Bool = false) {
        guard let c = current else { current = t; return }
        if t.id == c.id { current = t; return }
        if let i = next.firstIndex(where: { $0.id == t.id }) {
            past += [c] + next[..<i]
            next.removeFirst(i + 1)
            position += i + 1
        } else if t.id == past.last?.id {
            past.removeLast()
            next.insert(c, at: 0)
            position -= 1
        } else if guessed {
            // The song we slid to never played: swap it out, and forget what led us wrong.
            if skipped > 0 { next = [] } else { past = [] }
        } else if skipped < 0 {
            next.insert(c, at: 0)
            position -= 1
        } else {
            past.append(c)
            next = []
            position += 1
        }
        past = past.suffix(20)
        current = t
    }

    /// Moves the cards before Spotify answers. Nothing to move to: waits for Spotify.
    mutating func step(_ d: Int) {
        if let t = d > 0 ? next.first : past.last { move(to: t) }
    }

    /// -1 is the previous song, 1 the next.
    subscript(offset: Int) -> Track? {
        if offset == 0 { return current }
        if offset > 0 { return offset <= next.count ? next[offset - 1] : nil }
        return -offset <= past.count ? past[past.count + offset] : nil
    }
}

/// What the fingers on the middle pad mean while the music cards are open:
/// two moving sideways step one song, one held still skips on and on.
struct MusicGesture {
    private(set) var claimed = false        // the pad ignores these fingers until all have lifted
    private(set) var still: CGPoint?        // one finger that has not moved: a hold may start
    private var moved = false
    private var swipeFrom: CGPoint?
    private var swiped = false

    /// `down` is every finger on the middle pad. Returns a song step, if the fingers just made one.
    /// With `vertical`, a two-finger swipe up also steps on and down steps back (trackpad y grows upwards).
    mutating func feed(_ down: [CGPoint], vertical: Bool = false) -> Int? {
        if down.isEmpty { self = MusicGesture(); return nil }
        if down.count >= 2 {
            still = nil
            let at = CGPoint(x: down.reduce(0) { $0 + $1.x } / CGFloat(down.count), y: down.reduce(0) { $0 + $1.y } / CGFloat(down.count))
            guard let from = swipeFrom else { swipeFrom = at; claimed = true; return nil }
            let dx = at.x - from.x, dy = vertical ? at.y - from.y : 0
            guard !swiped, max(abs(dx), abs(dy)) > 0.08 else { return nil }
            swiped = true
            if abs(dy) > abs(dx) { return dy > 0 ? 1 : -1 }
            return dx < 0 ? 1 : -1        // fingers move left: next song, as with pages
        }
        guard !claimed, !moved else { if moved { still = nil }; return nil }
        if let s = still {
            if hypot(down[0].x - s.x, down[0].y - s.y) > 0.03 { moved = true; still = nil }
        } else {
            still = down[0]
        }
        return nil
    }

    /// The hold timer fired. True if the finger is still there and still.
    mutating func hold() -> Bool {
        if still != nil { claimed = true }
        return still != nil
    }
}
