import SwiftUI

/// In for three seconds, hold for three, out for four, for a minute.
struct Breath: Equatable {
    enum Phase: String { case inhale = "Inhale", hold = "Hold In", exhale = "Exhale" }
    static let inhale = 3.0, hold = 3.0, exhale = 4.0, length = 60.0

    let phase: Phase
    let second: Int        // counts down to 1 within the phase
    let fill: Double       // how full the breath is, 0...1: quick to start, slow to finish

    init(at elapsed: Double) {
        let t = max(elapsed, 0).truncatingRemainder(dividingBy: Self.inhale + Self.hold + Self.exhale)
        let left: Double
        if t < Self.inhale { phase = .inhale; left = Self.inhale - t; fill = sin(t / Self.inhale * .pi / 2) }
        else if t < Self.inhale + Self.hold { phase = .hold; left = Self.inhale + Self.hold - t; fill = 1 }
        else { phase = .exhale; left = Self.inhale + Self.hold + Self.exhale - t; fill = sin(left / Self.exhale * .pi / 2) }
        second = Int(left.rounded(.up))
    }
}

/// Takes the pad's place, as the game does.
struct BreathingView: View {
    let since: Date
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        // Once a second is enough for the clock that ends it; the ring stops with it.
        TimelineView(.periodic(from: since, by: 1)) { clock in
            if clock.date.timeIntervalSince(since) >= Breath.length { done } else { breathing }
        }
        .frame(width: Layout.box.width, height: Layout.box.height)
    }

    private var done: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 40, style: .continuous).fill(.black)
            VStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(.green)
                Text("Well done!").font(.system(size: 28, weight: .bold))
                Text("You gave yourself a minute to breathe.\nCarry that calm into what comes next.")
                    .font(.system(size: 14)).foregroundStyle(.gray).multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }

    private var breathing: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(since)
            let b = Breath(at: t)
            ZStack {
                RoundedRectangle(cornerRadius: 40, style: .continuous).fill(.black)
                // With Reduce Motion the ring holds its size and fades instead.
                BreathRing()
                    .scaleEffect(still ? 1 : 0.65 + 0.35 * b.fill)
                    .opacity(still ? 0.3 + 0.7 * b.fill : 1)
                VStack(spacing: 4) {
                    Text(b.phase.rawValue).font(.system(size: 23, weight: .bold))
                    Text("\(b.second)s").font(.system(size: 16, weight: .semibold)).foregroundStyle(.gray)
                }
                .accessibilityElement(children: .combine)
            }
            .foregroundStyle(.white)
        }
    }
}

/// Green at the hole, through blue, to purple at the rim.
struct BreathRing: View {
    private static let size = 271.0, hole = 161.0

    var body: some View {
        Circle()
            .strokeBorder(RadialGradient(stops: [.init(color: Color(hex: 0x0FCB8C), location: 0), .init(color: Color(hex: 0x1B6FD4), location: 0.45),
                                                 .init(color: Color(hex: 0x8B3FD1), location: 0.9)],
                                         center: .center, startRadius: Self.hole / 2, endRadius: Self.size / 2),
                          lineWidth: (Self.size - Self.hole) / 2)
            .frame(width: Self.size, height: Self.size)
    }
}
