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
    private static let gray = Color(hex: 0xA3A3A3)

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
            VStack(spacing: 32) {
                // Floats up 7 points and back every 3.2 seconds.
                TimelineView(.animation(paused: still)) { context in
                    let t = context.date.timeIntervalSince(since) - Breath.length
                    SVGIcon(name: "breathe-mascot").offset(y: still ? 0 : -3.5 * (1 - cos(2 * .pi * t / 3.2)))
                }
                .frame(width: 173, height: 119.9)
                VStack(spacing: 4) {
                    Text("Well Done!").font(Theme.font(24, .bold)).frame(height: 36)
                    // 3 makes Onest's own line 24 points, as in Figma.
                    Text("You gave yourself a minute to breathe.\nCarry that calm into what comes next.")
                        .font(Theme.font(16, .medium)).foregroundStyle(Self.gray).multilineTextAlignment(.center)
                        .lineSpacing(3).frame(height: 48)
                }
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
                SVGIcon(name: "breathe-ring")
                    .scaleEffect(still ? 1 : 0.65 + 0.35 * b.fill)
                    .opacity(still ? 0.3 + 0.7 * b.fill : 1)
                VStack(spacing: 0) {
                    Text(b.phase.rawValue).font(Theme.font(24, .bold)).frame(height: 36)
                    Text("\(b.second)s").font(Theme.font(20, .bold)).foregroundStyle(Self.gray).frame(height: 30)
                }
                .accessibilityElement(children: .combine)
            }
            .foregroundStyle(.white)
        }
    }
}
