import AVFoundation
import SwiftUI

/// The ASAP mascot, or a pixel-art pet, living on the shelf: it sits, strolls, naps, comes over to the pointer, and answers clicks:
/// once it speaks, twice it swipes a paw, three times it runs a lap of the shelf.
enum Mascot: String, CaseIterable {
    case asap, cat, dog, fox, rabbit, panda, frog, duck, penguin, none

    var title: String { self == .asap ? "ASAP" : rawValue.capitalized }

    var greeting: String {
        switch self {
        case .asap: "Hi there!"
        case .dog: "Woof woof!"
        case .fox: "Yip yip!"
        case .rabbit: "Squeak!"
        case .panda: "Hmm!"
        case .frog: "Ribbit!"
        case .duck: "Quack!"
        case .penguin: "Honk!"
        case .cat: "Meow!"
        case .none: ""
        }
    }

    // Retain one player so a new click replaces the previous sound.
    private static var player: AVAudioPlayer?

    func playSound() {
        Self.player?.stop()
        guard self != .none,
              let url = Bundle.main.url(forResource: rawValue, withExtension: "wav", subdirectory: "PetSounds")
        else { return }
        Self.player = try? AVAudioPlayer(contentsOf: url)
        Self.player?.play()
    }

    static let cell = 4.0                       // one sprite pixel, in `Layout.size`'s points
    static let columns = 22, rows = 16          // every pose, drawn facing right
    static let size = CGSize(width: Double(columns + 2) * cell, height: Double(rows + 2) * cell)   // with room for the outline

    enum Pose: Equatable { case sit, blink, walk(Int), lie, swipe }

    struct Cell: Hashable { let x: Int, y: Int }

    /// The coloured pixels of a pose, without the outline. F fur, S shade, L light, D dark parts, E eyes (and the dog's nose), N pink or orange, C collar, K black.
    func pixels(_ pose: Pose) -> [Cell: Character] {
        guard self != .none, self != .asap else { return [:] }   // ASAP is drawn from `MascotArt`
        let art: (sit: [String], stand: [String], lie: [String]) = switch self {
        case .cat, .none, .asap: (Self.catSit, Self.catStand, Self.catLie)
        case .dog: (Self.dogSit, Self.dogStand, Self.dogLie)
        case .fox: (Self.foxSit, Self.foxStand, Self.foxLie)
        case .rabbit: (Self.rabbitSit, Self.rabbitStand, Self.rabbitLie)
        case .panda: (Self.pandaSit, Self.pandaStand, Self.pandaLie)
        case .frog: (Self.frogSit, Self.frogStand, Self.frogLie)
        case .duck: (Self.duckSit, Self.duckStand, Self.duckLie)
        case .penguin: (Self.penguinSit, Self.penguinStand, Self.penguinLie)
        }
        let grid: [String] = switch pose {
        case .sit, .blink, .swipe: art.sit
        case .walk: art.stand
        case .lie: art.lie
        }
        var out: [Cell: Character] = [:]
        for (y, row) in grid.enumerated() {
            for (x, c) in row.enumerated() where c != "." { out[Cell(x: x, y: y)] = pose == .blink && c == "E" && (self != .dog || y < 5) ? "S" : c }
        }
        if pose == .swipe { for x in 18...21 { out[Cell(x: x, y: 10)] = "F"; out[Cell(x: x, y: 11)] = "L" } }
        if case .walk(let frame) = pose {
            // Far legs first, so the near ones cover them.
            let near: Character = self == .panda ? "D" : self == .duck || self == .penguin ? "N" : "F"
            let far: Character = near == "F" ? "S" : near == "D" ? "K" : "N"
            // Birds walk on two.
            let legs = self == .duck || self == .penguin ? [(12, 2, far), (9, 0, near)] : [(6, 2, far), (16, 0, far), (3, 0, near), (13, 2, near)]
            for (hip, phase, colour) in legs {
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

    private static let foxSit = [
        "......................",
        "......................",
        ".............D.....D..",
        ".............DD...DD..",
        ".............FFF.FFF..",
        ".............FFFFFFF..",
        ".............FFEFFEFF.",
        ".............LLFFFFFFK",
        "..............LLLLLLL.",
        "...........FFFFFLLL...",
        ".LL......FFFFFFFLLL...",
        "LLLF....FFFFFFFFLLFF..",
        "LFFF...FFFSSSFFFFFFF..",
        ".FFFF..FFSFFFSFFFSFF..",
        "..FFFF.FFSFFFSFFFSFF..",
        "...FFFFFFFFFFDDLLDDLL.",
    ]
    private static let foxStand = [
        "......................",
        ".............D.....D..",
        ".LL..........DD...DD..",
        "LLLF.........FFF.FFF..",
        "LFFF.........FFFFFFF..",
        ".FFF.........FFEFFEFF.",
        "..FF.........LLFFFFFFK",
        "...F..........LLLLLLL.",
        "....FFFFFFFFFFFFLLL...",
        "..FFFSFFSFFFFFFFLLFF..",
        "..FFFSFFSFFFFFFFLFF...",
        "..FFFFFFFFFFFFFFFFF...",
        "...FFFFFFFFFFFFFFF....",
        "......................",
        "......................",
        "......................",
    ]
    private static let foxLie = [
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        ".............D.....D..",
        ".............DD...DD..",
        ".......FFFFFFFFFFFFF..",
        ".....FFFFFFFFFFSSFFSS.",
        "....FFFSFFSFFFLLFFFFFK",
        "...FFFFSFFSFFFLLLLLL..",
        "LLFFFFFFFFFFFFFFFFF...",
        "LLLFSSSSSSSSFFDDFFDD..",
    ]
    private static let rabbitSit = [
        "..............FF..FF..",
        "..............FN..FN..",
        "..............FN..FN..",
        "..............FN..FN..",
        "..............FFFFFF..",
        ".............FFFFFFFF.",
        ".............FFFFEFFF.",
        ".............FFFFFFFFN",
        ".............FFFFFFLL.",
        "..............FFFFFF..",
        "...........FFFFFLLLF..",
        ".........FFFFFFFLLLF..",
        "........FFFSSSFFLLFF..",
        ".......FFFSFFFSFFFFF..",
        ".....LLFFSFFFFFSFFFF..",
        ".....LLFFFFFFFFLLFLL..",
    ]
    private static let rabbitStand = [
        "......................",
        "..............FF..FF..",
        "..............FN..FN..",
        "..............FN..FN..",
        "..............FFFFFF..",
        ".............FFFFFFFF.",
        ".............FFFFEFFF.",
        ".............FFFFFFFFN",
        ".............FFFFFFLL.",
        ".......FFFFFFFFFFFF...",
        ".....FFFFFFFFFFFLLF...",
        "..LLFFFFSSFFFFFFLF....",
        "..LLFFFSFFSFFFFFF.....",
        "......................",
        "......................",
        "......................",
    ]
    private static let rabbitLie = [
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        ".........FFFFFF.......",
        ".........NNNNNFFFFFF..",
        ".............FFFFFFFF.",
        ".............FFFFSSFF.",
        ".......FFFFFFFFFFFFFFN",
        ".....FFFSSSFFFFFFFFLL.",
        "..LLFFSFFFSFFFFFFFF...",
        "..LLFFFFFFFFFLLFFLL...",
    ]
    private static let pandaSit = [
        "......................",
        "......................",
        "............DD.....DD.",
        "............DDFFFFFDD.",
        ".............FFFFFFFF.",
        "............FFDDFFDDF.",
        "............FFDEFFEDF.",
        "............FFFFKKFFF.",
        "............FFFFFFFFF.",
        "...........DDDDDDDDD..",
        ".........FFDDDDDFFDD..",
        "........FFFFDDDFFFDD..",
        ".......FFFFFFFFFFFDD..",
        "......FFFFFFFFFFFFDD..",
        ".....FFDDDDFFFFFFFDD..",
        ".....FFDDDDDFFFFFDDD..",
    ]
    private static let pandaStand = [
        "......................",
        "......................",
        "............DD.....DD.",
        "............DDFFFFFDD.",
        ".............FFFFFFFF.",
        "............FFDDFFDDF.",
        "............FFDEFFEDF.",
        "............FFFFKKFFF.",
        "............FFFFFFFFF.",
        "....FFFFFDDDDFFFFFF...",
        "...FFFFFFDDDDFFFFF....",
        "..FFFFFFFDDDDFFFF.....",
        "...FFFFFFDDDDFFF......",
        "......................",
        "......................",
        "......................",
    ]
    private static let pandaLie = [
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "............DD.....DD.",
        "............DDFFFFFDD.",
        ".............FFFFFFFF.",
        ".......FFFFFFFDDFFDDF.",
        ".....FFFFDDDFFDSFFSDF.",
        "...FFFFFFDDDFFFFKKFFF.",
        "..FFDDDDFDDDFFFFFFFF..",
        "..FDDDDDDDDDDDFFDDDDD.",
    ]
    private static let frogSit = [
        "......................",
        "......................",
        "......................",
        "..............FFF..FFF",
        "..............FEF..FEF",
        ".............FFFFFFFFF",
        "............FFFFFFFFFF",
        "............FFKKKKKKKK",
        "...........FFFLLLLLLL.",
        ".........FFFFFLLLLLL..",
        ".......FFFFFFFFLLLL...",
        ".....FFFSSSFFFFLLFF...",
        "....FFSFFFSFFFFFFFF...",
        "...FFSFFFFFSFFF..FF...",
        "...FSSSSFFFSFFF..FF...",
        "..SSSSSSSSFFFFFFFFFF..",
    ]
    private static let frogStand = [
        "......................",
        "......................",
        "......................",
        "..............FFF..FFF",
        "..............FEF..FEF",
        ".............FFFFFFFFF",
        "............FFFFFFFFFF",
        "......FFFFFFFFKKKKKKKK",
        "....FFFFFFFFFFLLLLLLL.",
        "...FFSSSFFFFFFFLLLL...",
        "..FFSFFFSFFFFFFFF.....",
        "..FSFFFFFSFFFFFF......",
        "...SSFFFSSFFFFF.......",
        "......................",
        "......................",
        "......................",
    ]
    private static let frogLie = [
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "..............FFF..FFF",
        "..............FSF..FSF",
        ".............FFFFFFFFF",
        "........FFFFFFFFFFFFFF",
        ".....FFFFFFFFFKKKKKKKK",
        "...FFFSSSFFFFFLLLLLLL.",
        "..FFSFFFFSFFFFLLLLFF..",
        "SSSSSSSSSSSFFFFFFFFFF.",
    ]
    private static let duckSit = [
        "......................",
        "......................",
        "......................",
        "...............FFFF...",
        "..............FFFFFF..",
        "..............FFFEFF..",
        "..............FFFFFFNN",
        "..............FFFFFNNN",
        "...............FFFF...",
        "..............FFFF....",
        ".F.........FFFFFFF....",
        ".FF.....FFFFFFFFFF....",
        ".FFFFFFFFSSSSSFFFF....",
        "..FFFFFFFFSSSSSFFF....",
        "...FFFFFFFFSSSFFF.....",
        ".....FFFFFFFFFF.......",
    ]
    private static let duckStand = [
        "......................",
        "...............FFFF...",
        "..............FFFFFF..",
        "..............FFFEFF..",
        "..............FFFFFFNN",
        "..............FFFFFNNN",
        "...............FFFF...",
        ".F............FFFF....",
        ".FF........FFFFFFF....",
        ".FFFFFFFFFFFFFFFFF....",
        "..FFFFSSSSSSFFFFF.....",
        "...FFFFSSSSFFFFF......",
        ".....FFFFFFFFF........",
        "......................",
        "......................",
        "......................",
    ]
    private static let duckLie = [
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "...............FFFF...",
        "..............FFFFFF..",
        "..............FFFEFF..",
        "..............FFFFFFNN",
        "..............FFFFFNNN",
        "...............FFFF...",
        ".FF.....FFFFFFFFF.....",
        ".FFFFFFFSSSSSSFFFF....",
        "..FFFFFFFSSSSSFFF.....",
        "....FFFFFFFFFFF.......",
    ]
    private static let penguinSit = [
        "......................",
        "......................",
        "..............DDDD....",
        ".............DDDDDD...",
        "............DDDLLEL...",
        "............DDDLLLLNN.",
        "............DDDLLLL...",
        "...........DDDDLLLL...",
        "..........DDDDDLLLLL..",
        "..........DDSDDLLLLL..",
        ".........DDSSDDLLLLL..",
        ".........DDSDDDLLLLL..",
        ".........DSDDDDLLLLL..",
        "........DDDDDDDLLLL...",
        ".......DDDDDDDLLLL....",
        ".............NNNNNN...",
    ]
    private static let penguinStand = [
        "......................",
        "......................",
        "......................",
        "..............DDDD....",
        ".............DDDDDD...",
        "............DDDLLEL...",
        "............DDDLLLLNN.",
        "...........DDDDLLLL...",
        "..........DDDDDLLLLL..",
        ".........DDSSSDLLLLL..",
        "........DDSSDDDLLLLL..",
        ".........DDDDDDLLLL...",
        "..........DDDDLLLL....",
        "......................",
        "......................",
        "......................",
    ]
    private static let penguinLie = [
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        "......................",
        ".............DDDD.....",
        "............DDDDDDD...",
        "............DDDLLSL...",
        ".....DDDDDDDDDDLLLLNN.",
        "...DDDDSSSSSDDDLLLL...",
        "..DDDDDDSSSSSDDLLLL...",
        ".DDDDDDDDDDDLLLLLL....",
        "NNLLLLLLLLLLLLLNN.....",
    ]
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
        // Fur, shade, light.
        let coat: (Int, Int, Int) = switch self {
        case .cat, .none, .asap: (0xFAF7F0, 0xC2BDB8, 0xFFFFFF)
        case .dog: (0xE6A84F, 0xB87D33, 0xF7D994)
        case .fox: (0xE8702A, 0xB5501A, 0xFFF4E6)
        case .rabbit: (0xD9C3AE, 0xAE9580, 0xFFF8F0)
        case .panda: (0xF7F7F5, 0x9A9A9A, 0xFFFFFF)
        case .frog: (0x6CC04A, 0x46902F, 0xD9F0A3)
        case .duck: (0xFFD93B, 0xE0AE1C, 0xFFF0A0)
        case .penguin: (0x2E3A52, 0x5A6B8C, 0xF5F7FA)
        }
        let hex = switch c {
        case "F": coat.0
        case "S": coat.1
        case "L": coat.2
        case "D": self == .panda || self == .fox ? 0x2B2422 : self == .penguin ? 0x2E3A52 : 0x9E6326
        case "E": self == .cat ? 0x3380D9 : 0x24170F
        case "N": self == .duck || self == .penguin ? 0xFF8A1F : 0xF2809E
        case "C": 0xD93D38
        case "K": 0x17110F
        default: 0x2B1F1A     // the outline
        }
        return Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    /// Draws a pose in a `size` area, outlined so it shows up on any wallpaper.
    func draw(_ pose: Pose, in context: GraphicsContext) {
        if self == .asap { return Self.drawASAP(pose, in: context) }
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

    /// Stands on the bottom of `size`: it waddles to walk on its legs. Idle, it is only the face.
    private static func drawASAP(_ pose: Pose, in context: GraphicsContext) {
        var context = context
        let scale = size.height / MascotArt.size.height
        context.translateBy(x: size.width / 2, y: size.height)    // turns about its feet
        switch pose {
        case .walk(let frame): context.rotate(by: .radians([-0.08, 0, 0.08, 0][frame % 4]))
        case .swipe: context.rotate(by: .radians(0.22))
        case .sit, .blink, .lie: break
        }
        context.scaleBy(x: scale, y: scale)
        let standing = if case .walk = pose { true } else { false }
        let drop = standing ? 0 : MascotArt.size.height - MascotArt.head.boundingBox.maxY - 13   // 13: the blue rim
        context.translateBy(x: -MascotArt.size.width / 2, y: drop - MascotArt.size.height)
        for (path, colour) in MascotArt.layers(eyesClosed: pose == .blink || pose == .lie, standing: standing) { context.fill(Path(path), with: .color(Color(cgColor: colour))) }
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

    var body: some View {
        if mascot != .none {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still || !moving)) { context in
                figure.onChange(of: context.date) { old, new in
                    // Only the pointer in the strip just above the shelf calls it over.
                    let above = pointer().flatMap { $0.y < 0 && $0.y > -(Mascot.size.height + 6) && $0.x > 0 && $0.x < Layout.size.width ? Double($0.x) : nil }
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
                    Text(mascot.greeting).font(Theme.font(14, .bold)).foregroundStyle(.black)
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
        mascot.playSound()
    }
}
