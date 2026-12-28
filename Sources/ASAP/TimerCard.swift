import SwiftUI

/// The running timer, as an island that grows out of the notch. It stays up with the pad gone, until it is dismissed.
@Observable final class TimerModel {
    /// Closed is the bare notch, compact has the time beside it, open is a card with the buttons just below the notch.
    enum Island {
        case closed, compact, open

        /// What a running timer shows. Tucked: another card is up just below, so stay out of its way.
        static func running(ringing: Bool, hovering: Bool, age: TimeInterval, tucked: Bool) -> Island {
            ringing || (!tucked && (hovering || age < 3)) ? .open : .compact
        }
    }

    private(set) var countdown: Countdown?
    private(set) var now = Date()
    private(set) var ringing = false
    private(set) var island = Island.closed
    private(set) var notch = CGSize(width: 180, height: 32)
    @ObservationIgnored var onRing: () -> Void = {}
    @ObservationIgnored private var tick: Timer?
    @ObservationIgnored private var started = Date()
    @ObservationIgnored private var tucked = false
    @ObservationIgnored private var hidden = false       // a screenshot is being taken
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var top = CGPoint.zero   // middle of the screen's top edge
    @ObservationIgnored private let sound = NSSound(named: "Glass")

    static let wing = 68.0                               // on each side of the notch when compact
    static let card = CGSize(width: 233, height: 89)     // open, as in Figma
    static let gap = 8.0                                 // between the notch and the open card
    static let flare = 12.0                              // the compact island's outward curve into the top edge
    private(set) var zoom: CGFloat = 1                   // the contents; the notch is as big as it is

    func size(_ island: Island) -> CGSize {
        switch island {
        case .closed: notch
        case .compact: CGSize(width: notch.width + 2 * (Self.wing * zoom + Self.flare), height: notch.height)
        case .open: CGSize(width: max(Self.card.width * zoom, size(.compact).width), height: notch.height + (Self.gap + Self.card.height) * zoom)
        }
    }

    init() {
        // A monitor plugged in or out, or the resolution changed, while a timer runs.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.show() }
    }

    func start(minutes: Int) {
        cancel()
        now = Date()
        started = now
        countdown = Countdown(length: Double(minutes) * 60, now: now)
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common)
        tick = t
        show()
    }

    func togglePause() {
        guard !ringing else { return }
        now = Date()
        countdown?.togglePause(at: now)
    }

    func cancel() {
        tick?.invalidate()
        sound?.stop()
        ringing = false
        countdown = nil
        set(.closed)
        // Let it shrink back into the notch first, unless another timer started meanwhile.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            if self?.countdown == nil { self?.panel?.orderOut(nil) }
        }
    }

    /// Only the island itself, not the clear space around it.
    func contains(_ p: NSPoint) -> Bool {
        guard panel?.isVisible == true, island != .closed else { return false }
        let s = size(island)
        return CGRect(x: top.x - s.width / 2, y: top.y - s.height, width: s.width, height: s.height + 1).contains(p)
    }

    func setCovered(tucked: Bool, hidden: Bool = false) {
        self.tucked = tucked
        self.hidden = hidden
        if hidden { panel?.orderOut(nil) } else { show() }
    }

    private func show() {
        guard countdown != nil, !hidden, let screen = NSScreen.main else { return }
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notch = CGSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
        } else {
            notch = CGSize(width: 120, height: max(24, screen.frame.maxY - screen.visibleFrame.maxY))   // no notch: a pill in the menu bar
        }
        top = CGPoint(x: screen.frame.midX, y: screen.frame.maxY)
        zoom = NotchPanel.fit(screenWidth: screen.frame.width)
        if panel == nil {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .screenSaver
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = FirstClickHostingView(rootView: TimerView(model: self).font(Theme.font(13)))
            panel = p
        }
        let room = size(.open)
        panel?.setFrame(NSRect(x: top.x - room.width / 2, y: top.y - room.height, width: room.width, height: room.height), display: true)
        panel?.presentMacPadPanel()
        DispatchQueue.main.async { [weak self] in self?.settle() }   // after the closed shape is on screen, so it grows
    }

    private func settle() {
        guard countdown != nil else { return }
        set(.running(ringing: ringing, hovering: contains(NSEvent.mouseLocation), age: now.timeIntervalSince(started), tucked: tucked))
    }

    private func set(_ new: Island) {
        panel?.ignoresMouseEvents = new != .open   // nothing to click otherwise: the menu bar beneath keeps working
        guard new != island else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(still ? nil : .spring(duration: 0.36, bounce: 0.08)) { island = new }
    }

    private func step() {
        now = Date()
        settle()
        guard !ringing, countdown?.remaining(at: now) == 0 else { return }
        ringing = true
        sound?.loops = true
        sound?.play()
        onRing()
        settle()
    }
}

struct TimerView: View {
    var model: TimerModel

    var body: some View {
        let c = model.countdown
        let left = c?.remaining(at: model.now) ?? 0
        let open = model.island == .open
        let size = open ? CGSize(width: TimerModel.card.width * model.zoom, height: TimerModel.card.height * model.zoom) : model.size(model.island)
        // Open, it has left the notch and is round all over; otherwise it is part of the notch, square on top.
        let top = open ? 16 * model.zoom : 0, bottom = open ? 16 * model.zoom : model.island == .compact ? 16 : 10
        let flare = model.island == .compact ? TimerModel.flare : 0
        ZStack(alignment: .top) {
            IslandShape(flare: flare, top: top, bottom: bottom).fill(.black)
            // Content fades in once the shape has grown, and is gone at once when it shrinks.
            if model.island == .compact { compact(left, paused: c?.end == nil).transition(Self.fade) }
            if open { card(paused: c?.end == nil, left).transition(Self.fade) }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .padding(.top, open ? model.notch.height + TimerModel.gap * model.zoom : 0)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
    }

    private static let fade = AnyTransition.asymmetric(insertion: .opacity.animation(.easeIn(duration: 0.2).delay(0.15)),
                                                       removal: .opacity.animation(.easeOut(duration: 0.08)))

    private func compact(_ left: TimeInterval, paused: Bool) -> some View {
        HStack(spacing: 0) {
            Group {
                if paused { icon("timer-pause", 20).foregroundStyle(Theme.blue) } else { SVGIcon(name: "timer-clock-compact") }
            }
            .frame(width: TimerModel.wing)
            Spacer(minLength: model.notch.width / model.zoom)
            Text(Countdown.text(left)).font(Theme.font(14, .bold))
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: TimerModel.wing)
        }
        .padding(.horizontal, TimerModel.flare / model.zoom)
        .frame(width: model.size(.compact).width / model.zoom, height: model.notch.height / model.zoom)
        .scaleEffect(model.zoom, anchor: .top)
        .frame(width: model.size(.compact).width, height: model.notch.height, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Timer, \(Countdown.text(left)) left")
    }

    private func card(paused: Bool, _ left: TimeInterval) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                SVGIcon(name: "timer-clock")
                Text(model.ringing ? "Time’s up" : "Timer").font(Theme.font(14)).foregroundStyle(Color(white: 0x71 / 255))
            }
            .frame(height: 21)
            HStack(spacing: 12) {
                button(paused ? "pad-play" : "timer-pause", paused ? "Resume timer" : "Pause timer", Color(white: 0x1C / 255)) { model.togglePause() }
                    .disabled(model.ringing).opacity(model.ringing ? 0.3 : 1)
                Text(Countdown.text(left)).font(Theme.font(40, .bold))
                    .foregroundStyle(model.ringing ? .blue : .white).lineLimit(1).minimumScaleFactor(0.5)
                    .frame(width: 105, height: 40)
                button("timer-stop", "Stop timer", Color(red: 0xF3 / 255, green: 0x4F / 255, blue: 0x55 / 255).opacity(0.1)) { model.cancel() }
            }
        }
        .padding(.top, 8)
        .frame(width: TimerModel.card.width, height: TimerModel.card.height, alignment: .top)
        .scaleEffect(model.zoom, anchor: .top)
        .frame(width: TimerModel.card.width * model.zoom, height: TimerModel.card.height * model.zoom, alignment: .top)
    }

    /// A Figma icon tinted with the foreground style.
    @ViewBuilder private func icon(_ name: String, _ side: CGFloat) -> some View {
        if let image = Icons.template(name, side) { Image(nsImage: image) }
    }

    private func button(_ name: String, _ label: String, _ fill: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if name == "pad-play" { icon(name, 24) } else { SVGIcon(name: name) }
            }
            .frame(width: 40, height: 40).background(fill, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Black from the screen's top edge: `flare` curves outward into that edge, `top` rounds the corners of a detached card.
struct IslandShape: Shape {
    var flare: CGFloat, top: CGFloat, bottom: CGFloat

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(flare, .init(top, bottom)) }
        set { flare = newValue.first; top = newValue.second.first; bottom = newValue.second.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        // A quarter circle from `a` to `b` around the corner they share.
        func turn(_ a: CGPoint, _ corner: CGPoint, _ b: CGPoint) {
            func toward(_ x: CGPoint) -> CGPoint { CGPoint(x: x.x + 0.55 * (corner.x - x.x), y: x.y + 0.55 * (corner.y - x.y)) }
            p.addLine(to: a)
            p.addCurve(to: b, control1: toward(a), control2: toward(b))
        }
        let left = r.minX + flare, right = r.maxX - flare
        p.move(to: CGPoint(x: left - flare + top, y: r.minY))
        turn(CGPoint(x: right + flare - top, y: r.minY), CGPoint(x: right, y: r.minY), CGPoint(x: right, y: r.minY + flare + top))
        turn(CGPoint(x: right, y: r.maxY - bottom), CGPoint(x: right, y: r.maxY), CGPoint(x: right - bottom, y: r.maxY))
        turn(CGPoint(x: left + bottom, y: r.maxY), CGPoint(x: left, y: r.maxY), CGPoint(x: left, y: r.maxY - bottom))
        turn(CGPoint(x: left, y: r.minY + flare + top), CGPoint(x: left, y: r.minY), CGPoint(x: left - flare + top, y: r.minY))
        p.closeSubpath()
        return p
    }
}
