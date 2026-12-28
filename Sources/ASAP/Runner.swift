import SwiftUI

/// ASAP Run: the mascot jumps stacks of keyboard keys that keep coming faster. The field is 100 units wide.
struct Runner {
    /// A stack of `keys` keycaps. `height` is how high the runner's feet must be to clear it.
    struct Obstacle {
        var x: Double
        let keys: Int, width: Double, colour: Int   // `colour` picks the stack's colours and letters
        var height: Double { Double(keys) * Runner.keyHeight }
    }

    static let keyHeight = 5.5
    static let text = 23.0      // in the pad's points: 16 on screen at the default size
    static let playerX = 10.0, playerWidth = 9.0
    private static let jumpSpeed = 125.0, gravity = 400.0

    private(set) var y = 0.0            // feet above the ground
    private(set) var obstacles: [Obstacle] = []
    private(set) var distance = 0.0
    private(set) var over = false
    private(set) var landedAt = -100.0   // distance at the last landing, for the dust
    private(set) var best: Int
    private var velocity = 0.0
    private var untilNext = 60.0        // ground still to run before the next obstacle

    var score: Int { Int(distance / 5) }
    var speed: Double { min(45 + Double(score) * 0.09, 180) }   // tops out at score 1500

    init(best: Int = 0) { self.best = best }

    private static let jumpSound = NSSound(named: "Pop"), crashSound = NSSound(named: "Basso")
    /// What the last step is heard as: leaving the ground, or crashing.
    static func sound(from before: Runner, to after: Runner) -> NSSound? {
        if after.over && !before.over { return crashSound }
        return before.y == 0 && after.y > 0 ? jumpSound : nil
    }

    /// Jumps from the ground; after a crash, starts again.
    mutating func jump() {
        if over { self = Runner(best: best) }
        else if y == 0 { velocity = Runner.jumpSpeed }
    }

    mutating func step(_ dt: Double) {
        guard !over else { return }
        velocity -= Runner.gravity * dt
        let wasAirborne = y > 0
        y = max(0, y + velocity * dt)
        if y == 0 { velocity = 0 }
        if wasAirborne && y == 0 { landedAt = distance }
        distance += speed * dt
        for i in obstacles.indices { obstacles[i].x -= speed * dt }
        obstacles.removeAll { $0.x + $0.width < 0 }
        // Counted in ground run, not screen space: at speed a gap is longer than the screen.
        untilNext -= speed * dt
        if untilNext <= 0 {
            // Three high from 150, wide keys (never stacked) from 300.
            let wide = score >= 300 && Int.random(in: 0..<4) == 0
            let keys = wide ? 1 : Int.random(in: 1...(score < 150 ? 2 : 3)), width = wide ? 15.0 : 6.5
            obstacles.append(Obstacle(x: 100, keys: keys, width: width, colour: .random(in: 0..<8)))
            // Seconds between obstacles, shrinking with speed. A jump lasts 0.63, so even the shortest can be cleared.
            let tight = (speed - 45) / 135
            untilNext = width + speed * .random(in: (0.9 - 0.15 * tight)...(1.5 - 0.4 * tight))
        }
        // A unit of grace on every side, so a near miss feels like one.
        if obstacles.contains(where: { $0.x + 1 < Runner.playerX + Runner.playerWidth - 1 && $0.x + $0.width - 1 > Runner.playerX + 1 && y < $0.height - 1 }) {
            over = true
            best = max(best, score)
        }
    }
}

struct RunnerView: View {
    let game: Runner

    /// The subway-map colours, on black.
    private static let colours: [Color] = [
        rgb(247, 137, 15), rgb(251, 198, 15), rgb(23, 169, 84), rgb(242, 88, 62),
        rgb(179, 161, 245), rgb(63, 163, 239), rgb(224, 52, 138), rgb(217, 217, 217),
    ]
    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
    private static let letters = Array("QWERTASDFGZXCVB")
    private static let wideKeys = ["shift", "tab", "return", "⌘", "esc"]

    /// Its legs take turns on the ground and tuck up in the air.
    private static func drawMascot(_ game: Runner, in context: GraphicsContext, unit u: CGFloat, ground: CGFloat) {
        let stride = Int(game.distance / 4) % 2 == 0
        var lift: (back: CGFloat, front: CGFloat) = stride ? (14, 0) : (0, 14)
        if game.y > 0 { lift = (12, 12) }
        let scale: CGFloat = 14 * u / MascotArt.size.height
        let middle = CGFloat(Runner.playerX + Runner.playerWidth / 2) * u
        var c = context
        c.translateBy(x: middle - MascotArt.size.width / 2 * scale, y: ground - CGFloat(game.y) * u - MascotArt.size.height * scale)
        c.scaleBy(x: scale, y: scale)
        for (path, colour) in MascotArt.layers(eyesClosed: game.over, lift: lift) { c.fill(Path(path), with: .color(Color(cgColor: colour))) }
    }

    private static func draw(_ game: Runner, in c: GraphicsContext, size: CGSize) {
        let u = size.width / 100, ground = size.height * 0.68
        let ink = Color.white
        func box(_ x: Double, _ above: Double, _ w: Double, _ h: Double) -> CGRect {
            CGRect(x: x * u, y: ground - (above + h) * u, width: w * u, height: h * u)
        }
        func fill(_ r: CGRect, _ colour: Color, radius: Double = 0.8) {
            c.fill(Path(roundedRect: r, cornerRadius: radius * u, style: .continuous), with: .color(colour))
        }
        fill(CGRect(origin: .zero, size: size), .black, radius: 0)
        // The ground is four subway lines, their stations scrolling past.
        for line in 0..<4 {
            let below = Double(line) * 2.4
            fill(box(0, -below - 2.2, 100, 2.2), Self.colours[line], radius: 0)
            for i in 0..<3 {
                let x = 104 - (game.distance + Double(i) * 36 - Double(line) * 2.4).truncatingRemainder(dividingBy: 108)
                fill(box(x, -below - 1.9, 1.6, 1.6), .black, radius: 0.8)
            }
        }
        if game.score >= 500 && !game.over {   // speed lines once it gets quick
            for i in 0..<4 {
                let x = 100 - (game.distance * 1.6 + Double(i) * 31).truncatingRemainder(dividingBy: 124)
                fill(box(x, Double(18 + i * 7 % 17), 6, 0.3), Self.colours[i + 4], radius: 0)
            }
        }
        for o in game.obstacles {
            for i in 0..<o.keys {   // a darker lip under each cap makes it read as a key
                let above = Double(i) * Runner.keyHeight, colour = Self.colours[(o.colour + i) % Self.colours.count]
                let key = box(o.x, above + 0.15, o.width, Runner.keyHeight - 0.3)
                fill(key, colour); fill(key, .black.opacity(0.35))
                fill(box(o.x + 0.3, above + 0.85, o.width - 0.6, Runner.keyHeight - 1.3), colour, radius: 0.6)
                let label = o.width > 10 ? Self.wideKeys[(o.colour + i) % Self.wideKeys.count] : String(Self.letters[(o.colour * 3 + i) % Self.letters.count])
                c.draw(Text(label).font(Theme.font(Runner.text, .bold)).foregroundColor(.black),
                       at: CGPoint(x: key.midX, y: key.midY - 0.3 * u))
            }
        }
        let sinceLanding = game.distance - game.landedAt
        if sinceLanding < 8 && !game.over {   // a puff of dust
            for i in 0..<3 {
                let size = 1.6 - Double(i) * 0.4
                fill(box(Runner.playerX - Double(i) * 1.8 - sinceLanding * 0.6, sinceLanding * 0.15 * Double(i + 1), size, size), ink.opacity(1 - sinceLanding / 8), radius: size / 2)
            }
        }
        Self.drawMascot(game, in: c, unit: u, ground: ground)
        let x = Runner.playerX, y = game.y

        if game.over {   // a burst where it hit
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4, centre = CGPoint(x: (x + 7) * u, y: ground - (y + 8) * u)
                var ray = Path()
                ray.addLines([CGPoint(x: centre.x + cos(a) * 3 * u, y: centre.y + sin(a) * 3 * u), CGPoint(x: centre.x + cos(a) * 5.5 * u, y: centre.y + sin(a) * 5.5 * u)])
                c.stroke(ray, with: .color(ink), style: StrokeStyle(lineWidth: 0.6 * u, lineCap: .round))
            }
        }

        func label(_ s: String, size: Double, at p: CGPoint) {
            c.draw(Text(s).font(.system(size: size, weight: .bold, design: .monospaced)).foregroundColor(ink), at: p)
        }
        if game.score >= 100 && game.score % 100 < 15 && !game.over { label("★ \(game.score / 100 * 100)", size: Runner.text, at: CGPoint(x: size.width / 2, y: 7 * u)) }
        if game.over {
            label("GAME OVER", size: 6 * u, at: CGPoint(x: size.width / 2, y: size.height * 0.32))
            label("Space to run again", size: Runner.text, at: CGPoint(x: size.width / 2, y: size.height * 0.44))
        } else if game.score < 20 {
            label("Space to jump", size: Runner.text, at: CGPoint(x: size.width / 2, y: size.height * 0.3))
        }
    }

    var body: some View {
        Canvas { context, size in Self.draw(game, in: context, size: size) }
        .accessibilityLabel("ASAP Run, score \(game.score)")
    }
}
