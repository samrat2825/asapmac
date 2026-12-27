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
    static let card = CGSize(width: 229, height: 96)     // open
    static let gap = 8.0                                 // between the notch and the open card
    private(set) var zoom: CGFloat = 1                   // the contents; the notch is as big as it is

    func size(_ island: Island) -> CGSize {
        switch island {
        case .closed: notch
        case .compact: CGSize(width: notch.width + 2 * Self.wing * zoom, height: notch.height)
        case .open: CGSize(width: max(Self.card.width * zoom, notch.width + 2 * Self.wing * zoom), height: notch.height + (Self.gap + Self.card.height) * zoom)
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
            p.contentView = FirstClickHostingView(rootView: TimerView(model: self))
            panel = p
        }
        let room = size(.open)
        panel?.setFrame(NSRect(x: top.x - room.width / 2, y: top.y - room.height, width: room.width, height: room.height), display: true)
        panel?.orderFrontRegardless()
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
        withAnimation(still ? nil : .spring(duration: 0.4, bounce: 0.25)) { island = new }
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
        let top = open ? 20 * model.zoom : 0, bottom = open ? 20 * model.zoom : 10
        ZStack(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous).fill(.black)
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
            Image(systemName: paused ? "pause.fill" : "stopwatch").font(.system(size: 14, weight: .semibold)).foregroundStyle(.blue).frame(width: TimerModel.wing)
            Spacer(minLength: model.notch.width / model.zoom)
            Text(Countdown.text(left)).font(.system(size: 14, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: TimerModel.wing)
        }
        .frame(width: model.size(.compact).width / model.zoom, height: model.notch.height / model.zoom)
        .scaleEffect(model.zoom, anchor: .top)
        .frame(width: model.size(.compact).width, height: model.notch.height, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Timer, \(Countdown.text(left)) left")
    }

    private func card(paused: Bool, _ left: TimeInterval) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "stopwatch").fontWeight(.semibold).foregroundStyle(.blue)
                Text(model.ringing ? "Time’s up" : "Timer").foregroundStyle(.gray)
            }
            .font(.system(size: 14))
            HStack(spacing: 0) {
                button(paused ? "play" : nil, paused ? "Resume timer" : "Pause timer", .white, .white.opacity(0.07)) { model.togglePause() }
                    .disabled(model.ringing).opacity(model.ringing ? 0.3 : 1)
                Text(Countdown.text(left)).font(.system(size: 40, weight: .bold)).monospacedDigit()
                    .foregroundStyle(model.ringing ? .blue : .white).lineLimit(1).minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity)
                button("xmark", "Stop timer", Color(red: 1, green: 0.36, blue: 0.36), .red.opacity(0.2)) { model.cancel() }
            }
            .padding(.horizontal, 12)
        }
        .padding(.top, 10)
        .frame(width: TimerModel.card.width, height: TimerModel.card.height, alignment: .top)
        .scaleEffect(model.zoom, anchor: .top)
        .frame(width: TimerModel.card.width * model.zoom, height: TimerModel.card.height * model.zoom, alignment: .top)
    }

    private func button(_ symbol: String?, _ label: String, _ ink: Color, _ fill: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(size: 18, weight: .semibold)) }
                else {   // SF Symbols has no outlined pause
                    HStack(spacing: 4) { ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: 2.5).strokeBorder(lineWidth: 2).frame(width: 7, height: 19) } }
                }
            }
            .foregroundStyle(ink)
            .frame(width: 40, height: 40).background(fill, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
