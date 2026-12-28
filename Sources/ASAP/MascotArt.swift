import CoreGraphics

/// The ASAP mascot, with the path data of docs/mascot.svg (y-down, in its viewBox).
/// Built from parts, so each leg can lift on its own.
enum MascotArt {
    static let size = CGSize(width: 186, height: 200)
    static let blue = CGColor(srgbRed: 0x22 / 255.0, green: 0x7B / 255.0, blue: 1, alpha: 1)
    static let black = CGColor(srgbRed: 2 / 255.0, green: 2 / 255.0, blue: 2 / 255.0, alpha: 1)

    static let head = path("M148.553 26.5806C148.553 29.1765 148.553 30.4745 148.962 31.5037C149.55 32.9847 150.723 34.1576 152.204 34.7459C153.233 35.1548 154.531 35.1548 157.127 35.1548C159.724 35.1548 161.022 35.1548 162.052 35.5638C163.532 36.1521 164.705 37.3248 165.293 38.8055C165.702 39.8349 165.702 41.1331 165.702 43.7295V120.042C165.702 125.499 165.702 128.227 164.007 129.922C162.312 131.618 159.583 131.618 154.127 131.618H48.6606C43.2039 131.618 40.4755 131.618 38.7803 129.922C37.0851 128.227 37.0851 125.499 37.0851 120.042V112.325C37.0851 109.729 37.0851 108.431 36.6761 107.401C36.0878 105.92 34.9151 104.748 33.4343 104.159C32.405 103.75 31.1068 103.75 28.5104 103.75C25.914 103.75 24.6158 103.75 23.5864 103.342C22.1057 102.753 20.933 101.58 20.3447 100.1C19.9357 99.0704 19.9357 97.7722 19.9357 95.1758V29.5819C19.9357 24.1251 19.9357 21.3968 21.6309 19.7015C23.3261 18.0063 26.0545 18.0063 31.5112 18.0063H139.979C142.575 18.0063 143.873 18.0063 144.902 18.4152C146.383 19.0035 147.556 20.1764 148.144 21.6574C148.553 22.6867 148.553 23.9846 148.553 26.5806Z")
    /// Each foot with the thigh that joins it to the head: back, then front.
    static let legs = [(foot: path("M90.0318 162.273C90.0318 162.983 90.6076 163.559 91.3179 163.559C101.973 163.559 110.611 172.377 110.611 183.032C110.611 185.044 108.979 186.71 106.966 186.71H66.6666C64.7724 186.71 63.2369 185.174 63.2369 183.28V146.195C63.2369 140.738 63.2369 138.01 64.9321 136.315C66.6273 134.62 69.3557 134.62 74.8124 134.62H78.4562C83.913 134.62 86.6414 134.62 88.3366 136.315C90.0318 138.01 90.0318 140.738 90.0318 146.195V162.273Z"),
                        thigh: path("M92.1758 145.942L60.7717 151.876H59.5927V138.8H92.1758V145.942Z")),
                       (foot: path("M124.758 162.273C124.758 162.983 125.334 163.559 126.045 163.559C136.7 163.559 145.338 172.377 145.338 183.032C145.338 185.044 143.706 186.71 141.693 186.71H101.393C100.801 186.71 100.244 186.56 99.7585 186.296C99.688 186.258 99.6198 186.216 99.5524 186.173C98.5975 185.564 97.9636 184.496 97.9636 183.28V146.195C97.9636 140.738 97.9636 138.01 99.6588 136.315C101.354 134.62 104.082 134.62 109.539 134.62H113.183C118.64 134.62 121.368 134.62 123.063 136.315C124.758 138.01 124.758 140.738 124.758 146.195V162.273Z"),
                        thigh: path("M129.903 145.005L98.4994 150.161H97.3204V138.8H129.903V145.005Z"))]
    static let mouth = path("M117.256 90.461C120.926 90.461 124.018 93.5499 122.591 96.9308C121.754 98.9127 120.532 100.735 118.973 102.284C115.817 105.42 111.537 107.181 107.074 107.181C102.611 107.181 98.3309 105.42 95.1751 102.284C93.6159 100.735 92.3943 98.9127 91.5573 96.9308C90.1294 93.5499 93.2216 90.461 96.8917 90.461L107.074 90.461H117.256Z")

    static func eyes(closed: Bool) -> CGPath {
        let p = CGMutablePath()
        for (x, y, rx, ry) in [(92.6, 72.7, 9.2, 9.2), (121.5, 71.4, 9.2, 10.5)] {
            let half = closed ? 2 : ry
            p.addEllipse(in: CGRect(x: x - rx, y: y - half, width: rx * 2, height: half * 2))
        }
        return p
    }

    /// The band `width` wide centred on a path's edge.
    static func rim(_ path: CGPath, _ width: CGFloat) -> CGPath { path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4) }

    /// Everything, bottom layer first. `lift` raises the back and front legs; without `standing` there are none.
    static func layers(eyesClosed: Bool = false, standing: Bool = true, lift: (back: CGFloat, front: CGFloat) = (0, 0)) -> [(CGPath, CGColor)] {
        let legs = zip(standing ? legs : [], [lift.back, lift.front]).map { leg, up in
            var raise = CGAffineTransform(translationX: 0, y: -up)
            return (foot: leg.foot.copy(using: &raise)!, thigh: leg.thigh.copy(using: &raise)!)
        }
        // The blue rim that keeps it readable on dark backgrounds goes under everything.
        var out: [(CGPath, CGColor)] = ([head] + legs.map(\.foot)).flatMap { [(rim($0, 26), blue), ($0, blue)] }
        for leg in legs { out += [(rim(leg.foot, 16), black), (leg.foot, blue), (leg.thigh, black)] }
        return out + [(rim(head, 16), black), (head, blue), (eyes(closed: eyesClosed), black), (mouth, black)]
    }

    /// Reads SVG path data using absolute M, L, H, V, C and Z, which is all the artwork has.
    private static func path(_ d: String) -> CGPath {
        let p = CGMutablePath()
        let words = d.matches(of: #/[A-Z]|-?[0-9.]+/#).map { String($0.output) }
        var i = 0, command = ""
        func number() -> Double { defer { i += 1 }; return Double(words[i])! }
        func point() -> CGPoint { let x = number(); return CGPoint(x: x, y: number()) }
        while i < words.count {
            if words[i].first!.isLetter { command = words[i]; i += 1 }
            switch command {
            case "M": p.move(to: point()); command = "L"
            case "L": p.addLine(to: point())
            case "H": p.addLine(to: CGPoint(x: number(), y: p.currentPoint.y))
            case "V": p.addLine(to: CGPoint(x: p.currentPoint.x, y: number()))
            case "C": let a = point(), b = point(); p.addCurve(to: point(), control1: a, control2: b)
            case "Z": p.closeSubpath()
            default: preconditionFailure("unknown path command \(command)")
            }
        }
        return p
    }
}
