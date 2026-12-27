import AVFoundation
import SwiftUI

/// A pixel-art pet living on the shelf: it sits, strolls, naps, comes over to the pointer, and answers clicks:
/// once it speaks, twice it swipes a paw, three times it runs a lap of the shelf.
enum Mascot: String, CaseIterable {
    case cat, dog, none

    var title: String { rawValue.capitalized }

    /// What a single click gets out of it.
    var voice: (words: String, pitch: Float) { self == .dog ? ("Woof woof!", 1.6) : ("Meow!", 1.9) }

    static let cell = 3.0                       // one sprite pixel, in `Layout.size`'s points
    static let columns = 22, rows = 16          // every pose, drawn facing right
    static let size = CGSize(width: Double(columns + 2) * cell, height: Double(rows + 2) * cell)   // with room for the outline

    enum Pose: Equatable { case sit, blink, walk(Int), lie, swipe }

    struct Cell: Hashable { let x: Int, y: Int }

    /// The coloured pixels of a pose, without the outline. F fur, S shade, L light, D ears, E eyes and nose, N pink, C collar.
    func pixels(_ pose: Pose) -> [Cell: Character] {
        guard self != .none else { return [:] }
        let dog = self == .dog
        var grid: [String]
        switch pose {
        case .sit, .blink, .swipe: grid = dog ? Self.dogSit : Self.catSit
        case .walk: grid = dog ? Self.dogStand : Self.catStand
        case .lie: grid = dog ? Self.dogLie : Self.catLie
        }
        var out: [Cell: Character] = [:]
        for (y, row) in grid.enumerated() {
            for (x, c) in row.enumerated() where c != "." { out[Cell(x: x, y: y)] = pose == .blink && c == "E" && y < 5 + (dog ? 0 : 1) ? "S" : c }
        }
        if pose == .swipe { for x in 18...21 { out[Cell(x: x, y: 10)] = "F"; out[Cell(x: x, y: 11)] = "L" } }
        if case .walk(let frame) = pose {
            // Far legs first, so the near ones cover them.
            for (hip, phase, colour) in [(6, 2, "S"), (16, 0, "S"), (3, 0, "F"), (13, 2, "F")] as [(Int, Int, Character)] {
                let step = Self.foot((frame + phase) % 4)
                out[Cell(x: hip, y: 13)] = colour; out[Cell(x: hip + 1, y: 13)] = colour
                for y in 14...(step.lifted ? 14 : 15) {
                    out[Cell(x: hip + step.dx, y: y)] = colour; out[Cell(x: hip + step.dx + 1, y: y)] = colour
                }
            }
        }
        return out
    }

    /// Where a foot is in the walk cycle. Planted, it slides back one pixel a frame as the body moves one forward,
    /// so it stays put on the shelf.
    static func foot(_ phase: Int) -> (dx: Int, lifted: Bool) { ([1, 0, -1, 0][phase], phase == 3) }

    private static let catSit = [
        "......................",
        "..............F.....F.",
        ".............FNF...FNF",
        ".............FFFFFFFFF",
        ".............FFFFFFFFF",
        ".............FFEFFFEFF",
        ".............FFFFNNFFF",
        ".............LFFFFFFFL",
        "..............CCCCCCC.",
        "...........FFFFFLLLF..",
        ".........FFFFFFFLLLF..",
        "........FFFFFFFFLLFF..",
        ".F.....FFFSSSFFFFFFF..",
        "FF.....FFSFFFSFFFSFF..",
        "F......FFSFFFSFFFSFF..",
        "FFFFFFFFFFFFFSLLSLL...",
    ]
    private static let catStand = [
        "......................",
        "..............F.....F.",
        ".F...........FNF...FNF",
        "FF...........FFFFFFFFF",
        "F............FFFFFFFFF",
        "F............FFEFFFEFF",
        "FF...........FFFFNNFFF",
        ".F...........LFFFFFFFL",
        ".FFFFFFFFFFFFFCCCCCCC.",
        "..FFFSFFSFFFFFFFLLFF..",
        "..FFFSFFSFFFFFFFLFF...",
        "..FFFFFFFFFFFFFFFFF...",
        "...FFFFFFFFFFFFFFF....",
        "......................",
        "......................",
        "......................",
    ]
    private static let catLie = [
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "..............F.....F.",
        ".............FNF...FNF",
        ".......FFFFFFFFFFFFFFF",
        ".....FFFFFFFFFFSSFFSSF",
        "....FFFSFFSFFFFFFNNFFF",
        "...FFFFSFFSFFFLFFFFFL.",
        "FFFFFFFFFFFFFFFFFFFF..",
        "FFFSSSSSSSSSFFLLFFLL..",
    ]
    private static let dogSit = [
        "......................",
        "......................",
        "..............FFFFF...",
        ".............DDFFFFF..",
        "............DDDFFEFF..",
        "............DDDFFFLLLE",
        "............DDFFFLLLLL",
        "............DDFFFLLNN.",
        "..............CCCCCN..",
        "...........FFFFFLLLF..",
        ".........FFFFFFFLLLF..",
        "........FFFFFFFFLLFF..",
        ".......FFFSSSFFFFFFF..",
        "F......FFSFFFSFFFSFF..",
        "FF.....FFSFFFSFFFSFF..",
        ".FFFFFFFFFFFFSLLSLL...",
    ]
    private static let dogStand = [
        "......................",
        "......................",
        "..............FFFFF...",
        ".............DDFFFFF..",
        "F...........DDDFFEFF..",
        "FF..........DDDFFFLLLE",
        ".F..........DDFFFLLLLL",
        ".FF.........DDFFFLLNN.",
        "..FFFFFFFFFFFFCCCCCN..",
        "..FFFFFFFFFFFFFFLLF...",
        "..FFFFFFFFFFFFFFLFF...",
        "..FFFFFFFFFFFFFFFFF...",
        "...FFFFFFFFFFFFFFF....",
        "......................",
        "......................",
        "......................",
    ]
    private static let dogLie = [
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "..............FFFFF...",
        ".............DDFFFFF..",
        "............DDDFFSSF..",
        ".......FFFFFDDDFFFLLLE",
        ".....FFFFFFFDDFFFLLLLL",
        "....FFFFFFFFDDFFFFFF..",
        "...FFFFFFFFFFFFFFFF...",
        "FFFFFFFFFFFFFFFFFFLL..",
        "FFFSSSSSSSSSFFFLLLLL..",
    ]

    func colour(_ c: Character) -> Color {
        let dog = self == .dog
        return switch c {
        case "F": dog ? Color(red: 0.90, green: 0.66, blue: 0.31) : Color(red: 0.98, green: 0.97, blue: 0.94)
        case "S": dog ? Color(red: 0.72, green: 0.49, blue: 0.20) : Color(red: 0.76, green: 0.74, blue: 0.72)
        case "L": dog ? Color(red: 0.97, green: 0.85, blue: 0.58) : .white
        case "D": Color(red: 0.62, green: 0.39, blue: 0.15)
        case "E": dog ? Color(red: 0.14, green: 0.09, blue: 0.06) : Color(red: 0.20, green: 0.50, blue: 0.85)
        case "N": Color(red: 0.95, green: 0.50, blue: 0.62)
        case "C": Color(red: 0.85, green: 0.24, blue: 0.22)
        default: Color(red: 0.17, green: 0.12, blue: 0.10)     // the outline
        }
    }

    /// Draws a pose in a `size` area, outlined so it shows up on any wallpaper.
    func draw(_ pose: Pose, in context: GraphicsContext) {
        let filled = pixels(pose)
        func square(_ c: Cell, _ colour: Color) {
            // A hair over a cell, so scaling leaves no seams.
            context.fill(Path(CGRect(x: Double(c.x + 1) * Self.cell, y: Double(c.y + 1) * Self.cell, width: Self.cell + 0.3, height: Self.cell + 0.3)), with: .color(colour))
        }
        let edge = Set(filled.keys.flatMap { c in [Cell(x: c.x - 1, y: c.y), Cell(x: c.x + 1, y: c.y), Cell(x: c.x, y: c.y - 1), Cell(x: c.x, y: c.y + 1)] })
        for c in edge where filled[c] == nil { square(c, colour(" ")) }
        // In a fixed order, so the overlaps don't flicker from one tick to the next.
        for (c, ch) in filled.sorted(by: { ($0.key.y, $0.key.x) < ($1.key.y, $1.key.x) }) { square(c, colour(ch)) }
    }

    enum Trick: Equatable {
        case speak, swipe, run
        init(clicks: Int) { self = clicks <= 1 ? .speak : clicks == 2 ? .swipe : .run }
    }
}

/// What the pet is doing and where. Only a walk or run frame moves it, so it cannot slide.
struct Pet: Equatable {
    enum Activity: Equatable { case sit, lie, walk, run, swipe }

    static let farthest = ((Double(Layout.size.width) - Mascot.size.width) / Mascot.cell).rounded(.down) * Mascot.cell
    static let home = farthest - 2 * Mascot.cell

    var x = home                  // its left edge
    var facing = 1.0              // 1 right, -1 left
    var activity = Activity.sit
    var goals: [Double] = []      // where it is walking or running to, in turn
    var rest = 3.0                // seconds until it thinks of something else
    var clock = 0.0               // seconds into the current frame or activity
    var frame = 0

    var pose: Mascot.Pose {
        switch activity {
        case .walk, .run: .walk(frame % 4)
        case .lie: .lie
        case .swipe: clock.truncatingRemainder(dividingBy: 0.4) < 0.2 ? .swipe : .sit
        case .sit: clock.truncatingRemainder(dividingBy: 3.7) > 3.5 ? .blink : .sit
        }
    }

    /// `pointer` is where the mouse is along the shelf, when it is just above it. `roll` gives 0..<1.
    mutating func step(_ seconds: Double, pointer: Double? = nil, roll: () -> Double = { .random(in: 0..<1) }) {
        let dt = min(max(seconds, 0), 0.1)     // the pad may have been away
        if let pointer, activity != .run, activity != .swipe {
            let goal = Self.spot(pointer - Mascot.size.width / 2)
            if abs(goal - x) > (activity == .walk ? 0 : 60) { go([goal], .walk) }
        }
        clock += dt
        switch activity {
        case .walk, .run:
            let period = activity == .run ? 0.034 : 0.12
            while clock >= period, let goal = goals.first {
                clock -= period
                if abs(goal - x) < Mascot.cell {
                    goals.removeFirst()
                    if let next = goals.first { facing = next < x ? -1 : 1 } else { settle(.sit, 2 + 4 * roll()) }
                } else {
                    facing = goal < x ? -1 : 1
                    x += facing * Mascot.cell
                    frame += 1
                }
            }
        case .sit, .lie, .swipe:
            rest -= dt
            guard rest <= 0 else { return }
            if activity != .sit { settle(.sit, 2 + 4 * roll()) }
            else if pointer != nil { rest = 1 }      // stays by the pointer
            else if roll() < 0.3 { settle(.lie, 8 + 12 * roll()) }
            else {
                // A short stroll, turning back at the ends of the shelf.
                let far = 60 + 120 * roll(), way: Double = roll() < 0.5 ? -1 : 1
                let there = x + way * far
                go([Self.spot(there < 0 || there > Self.farthest ? x - way * far : there)], .walk)
            }
        }
    }

    mutating func perform(_ trick: Mascot.Trick) {
        switch trick {
        case .speak: settle(.sit, 2)
        case .swipe: settle(.swipe, 1.6)
        case .run: go([0, Self.home], .run)
        }
    }

    /// The nearest place on the shelf a whole number of sprite pixels along.
    static func spot(_ x: Double) -> Double { (min(max(x, 0), farthest) / Mascot.cell).rounded() * Mascot.cell }

    private mutating func go(_ to: [Double], _ how: Activity) {
        if activity != how { clock = 0 }
        activity = how
        goals = to
        if let first = to.first { facing = first < x ? -1 : 1 }
    }

    private mutating func settle(_ into: Activity, _ seconds: Double) {
        activity = into; rest = seconds; goals = []; clock = 0
    }
}

struct MascotView: View {
    let mascot: Mascot
    var moving = true
    var pointer: () -> CGPoint? = { nil }    // in `Layout.size`'s points
    @State private var pet = Pet()
    @State private var saying = false
    @State private var clicks = 0
    @State private var counting: DispatchWorkItem?
    @Environment(\.accessibilityReduceMotion) private var still
    private static let speaker = AVSpeechSynthesizer()

    var body: some View {
        if mascot != .none {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still || !moving)) { context in
                figure.onChange(of: context.date) { old, new in
                    // Only the pointer in the strip just above the shelf calls it over.
                    let above = pointer().flatMap { $0.y < 0 && $0.y > -60 && $0.x > 0 && $0.x < Layout.size.width ? Double($0.x) : nil }
                    pet.step(new.timeIntervalSince(old), pointer: above)
                }
            }
            .frame(width: Layout.size.width, height: Mascot.size.height, alignment: .topLeading)
        }
    }

    private var figure: some View {
        let pose = still ? .sit : pet.pose
        return Sprite(mascot: mascot, pose: pose).equatable()     // redrawn only when the pose changes
            .frame(width: Mascot.size.width, height: Mascot.size.height)
            .scaleEffect(x: still ? 1 : pet.facing, y: 1)
            .contentShape(Rectangle())
            .onTapGesture { click() }
            .accessibilityElement()
            .accessibilityLabel("\(mascot.title). Click to say hello")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { perform(.speak) }
            .overlay(alignment: .top) {
                if saying {
                    Text(mascot.voice.words).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.black)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(.white, in: Capsule()).fixedSize()
                        .offset(x: -28 * (still ? 1 : pet.facing), y: -20)    // over its back, clear of its head
                        .allowsHitTesting(false)
                }
            }
            .offset(x: pet.x)
    }

    private struct Sprite: View, Equatable {
        let mascot: Mascot, pose: Mascot.Pose
        var body: some View { Canvas { context, _ in mascot.draw(pose, in: context) } }
    }

    /// Clicks in quick succession count as one request: the trick starts once they stop.
    private func click() {
        counting?.cancel()
        clicks += 1
        let work = DispatchWorkItem { perform(Mascot.Trick(clicks: clicks)); clicks = 0 }
        counting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func perform(_ what: Mascot.Trick) {
        // With Reduce Motion it only answers with its voice.
        if !still { pet.perform(what) }
        guard still || what != .run else { return }
        saying = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { saying = false }
        let say = AVSpeechUtterance(string: mascot.voice.words)
        say.pitchMultiplier = mascot.voice.pitch
        Self.speaker.stopSpeaking(at: .immediate)
        Self.speaker.speak(say)
    }
}
