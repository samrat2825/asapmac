import SwiftUI

@Observable final class PadState {
    var zones: [Zone] = []
    var finger: CGPoint?
    var activeZone: Int?
    var clicked: ActionSpec?              // its tile answers for a moment
    var levels: [Dial: Double] = [:]
    var stroke: [CGPoint] = []
    var gesturing = false       // the gesture trackpad is up instead of the pad
    var ending: StrokeEnd?      // the line just drawn, on its way out
    var message: String?
    var messageFrom = 0.0       // how far to the side the message slides in from
    var stretch = 0.0           // how far the shelf is pulled past its end
    var away = false            // the pad is off screen, ready to arrive again
    var bare = false            // drawn without the pet, inside the welcome window
    @ObservationIgnored var anchor: CGRect?   // the screen rect the pad comes up over, instead of the user's placement
    var locked = false
    var page = 0
    var pages = 1
    /// While teaching a gesture: strokes drawn so far, nil otherwise.
    var recording: [[CGPoint]]?
    var scale = 1.0
    var timerMenu = false
    var timerChoice: TimerChoice?     // under the finger
    var minutes = 30                  // the list's own length
    var game: Runner?         // the pad is showing ASAP Run
    var muted = UserDefaults.standard.bool(forKey: "runner.muted") {   // ASAP Run's sounds
        didSet { UserDefaults.standard.set(muted, forKey: "runner.muted") }
    }
    var screen: PadScreen?    // or another feature has its place
    var shelfScroll = 0.0     // how far the shelf is scrolled, in `Layout.size` points
    var shown = false         // the pad is on screen, so the mascot may move
    var turning = false                  // the pad is mid-flip
    var busy: Bool { turning || game != nil || screen != nil }
    var formUp: Bool { switch screen { case .cardForm, .contactForm, .taskForm, .notesForm, .chat, .snippets: true; default: false } }
    var flip = 0.0            // degrees the pad is turned, for going between the cards and the form on their back
    // What a click or drag with the pointer does. Set by the Controller.
    @ObservationIgnored var press: (ActionSpec) -> Void = { _ in }
    @ObservationIgnored var insertSnippet: (Snippet) -> Void = { _ in }
    @ObservationIgnored var slide: (Dial, Double) -> Void = { _, _ in }
    @ObservationIgnored var turn: (Int) -> Void = { _ in }
    @ObservationIgnored var pick: (TimerChoice) -> Void = { _ in }
    @ObservationIgnored var jump: () -> Void = {}
    @ObservationIgnored var closeScreen: () -> Void = {}
    @ObservationIgnored var closeGesture: () -> Void = {}
    @ObservationIgnored var addFavorite: () -> Void = {}
    @ObservationIgnored var closeForm: () -> Void = {}
    @ObservationIgnored var addEntry: () -> Void = {}   // a task or a presenter note
    @ObservationIgnored var editNote: (Int) -> Void = { _ in }
    @ObservationIgnored var playing: () -> Bool = { false }   // is Spotify playing? The play tile shows pause then
    @ObservationIgnored var pointer: () -> CGPoint? = { nil }   // the mouse pointer in `Layout.size`'s points
    @ObservationIgnored var reached: () -> Void = {}             // a call or a message was started
    @ObservationIgnored var setPrivate: (Bool) -> Void = { _ in }
    /// Worth keeping out of screenshots: notes, a card number being typed, or one shown in full. Masked cards are not.
    var secret: Bool { switch screen { case .notes, .cardForm: true; case .cards: CardStore.shared.revealed; default: false } }
    @ObservationIgnored var editCard: (PaymentCard?) -> Void = { _ in }   // nil adds one
}

struct StrokeEnd: Equatable { let id = UUID(); let points: [CGPoint]; let matched: Bool }

enum PadScreen: Equatable { case breathing(since: Date), contacts, cards, cardForm(PaymentCard?), contactForm, notes, notesForm(Int?), tasks, taskForm, chat, snippets }

/// The pad as drawn in Figma, at `Layout.size`: the shelf of features above the outlined trackpad area.
struct PadView: View {
    var state: PadState
    @AppStorage("mascot") private var mascot = Mascot.asap
    @Environment(\.accessibilityReduceMotion) private var still
    private static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        let size = Layout.size, box = Layout.box
        ZStack(alignment: .topLeading) {
            if let game = state.game {
                ScreenWindow(state: state, gap: 12, accessory: {
                    HStack(spacing: 8) {
                        ScorePill(game: game)
                        PillButton(title: state.muted ? "Unmute (M)" : "Mute (M)", fill: .black) { state.muted.toggle() }
                    }
                }) {
                    RunnerView(game: game).onTapGesture { state.jump() }
                }
            } else if let screen = state.screen {
                switch screen {
                case .breathing(let since):
                    ScreenWindow(state: state, accessory: {
                        // Offered once the minute is up.
                        TimelineView(.periodic(from: since, by: 1)) { clock in
                            if clock.date.timeIntervalSince(since) >= Breath.length {
                                PillButton(title: "Breath Again", fill: .black) { state.screen = .breathing(since: Date()) }
                            }
                        }
                        .fixedSize()
                        .id(since)
                    }) { BreathingView(since: since).id(since) }
                case .contacts:
                    ScreenWindow(state: state, accessory: {
                        if Favorites.shared.removing == nil { PillButton(title: "Add Favorites", fill: .black) { state.addFavorite() } }
                    }) { FavoritesView(reached: { state.reached() }, pointer: state.pointer) }
                case .tasks:
                    ScreenWindow(state: state, gap: 12, accessory: {
                        PillButton(title: "Add Tasks", fill: .black) { state.addEntry() }
                    }) { TasksView() }
                case .notes:
                    ScreenWindow(state: state, gap: 12, accessory: {
                        PillButton(title: "New Notes", fill: .black) { state.addEntry() }
                    }) { NotesView(edit: state.editNote) }
                case .cards:
                    ScreenWindow(state: state, gap: 12, accessory: {
                        // Editing is offered once Touch ID has shown the card.
                        let card = CardStore.shared.revealed ? CardStore.shared.current : nil
                        PillButton(title: card == nil ? "Add Cards" : "Edit", fill: .black) { state.editCard(card) }
                    }) { CardsView() }
                case .cardForm, .contactForm, .taskForm, .notesForm, .chat, .snippets:
                    EmptyView()   // drawn by the window, unscaled
                }
            } else if state.gesturing {
                PillButton { state.closeGesture() }.offset(x: (box.width - 520) / 2, y: box.minY - 40)
                GestureSurface()
                    .frame(width: box.width, height: box.height)
                    .offset(y: box.minY)
                fingerLayer
            } else {
            Self.shape.fill(Color.black.opacity(Store.shared.config.opacity))   // readable on light and dark screens
                // The outline is the lock state: dashed while the key holds the pad up, solid and lighter once locked.
                .overlay(Self.shape.strokeBorder(Color(white: 0.4), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                // Locking draws the solid line round over the dashes.
                .overlay(Self.shape.inset(by: 0.75).trim(from: 0, to: state.locked ? 1 : 0).stroke(Color(white: 0.58), lineWidth: 1.5)
                    .animation(still ? nil : .easeInOut(duration: 0.25), value: state.locked))
                .accessibilityElement()
                .accessibilityLabel(state.locked ? "Trackpad, locked" : "Trackpad, unlocked")
                .frame(width: box.width, height: box.height)
                .offset(y: box.minY)
            // The pet walks along the top of the shelf.
            if !state.bare { MascotView(mascot: mascot, moving: state.shown, pointer: state.pointer).offset(y: -Mascot.size.height) }   // its feet on the shelf
            // The shelf is a window onto a longer row: what runs past its ends is cut off.
            ZStack(alignment: .topLeading) { tiles(shelf: true) }
                .offset(x: state.stretch)
                .frame(width: size.width, height: 89, alignment: .topLeading)
                .clipped()
            tiles(shelf: false)
            if state.pages > 1 { dots(state.pages, state.page) { state.turn($0) }.position(x: size.width / 2, y: 206) }
            fingerLayer
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// What follows the fingers, on either trackpad.
    private var fingerLayer: some View {
        let size = Layout.size
        return ZStack(alignment: .topLeading) {
            FingerGlow(state: state)
            StrokeLine(points: state.stroke).stroke(Color.yellow, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            if let end = state.ending { StrokeEndView(end: end).id(end.id) }
            ZStack {
                if let m = state.message {
                    Text(m).font(Theme.font(17, .bold)).foregroundStyle(.white).id(m)
                        .transition(.asymmetric(insertion: .offset(x: state.messageFrom, y: state.messageFrom == 0 ? 8 : 0).combined(with: .opacity), removal: .opacity))
                }
            }
            .animation(still ? nil : .smooth(duration: 0.22), value: state.message)
            .frame(width: size.width, height: 40)
            .position(x: size.width / 2, y: 341)
            .allowsHitTesting(false)
            ZStack(alignment: .topLeading) {
                if state.timerMenu {
                    TimerList(state: state).transition(.asymmetric(insertion: .scale(scale: 0.6, anchor: .topTrailing).combined(with: .opacity), removal: .identity))
                }
            }
            .animation(still ? nil : .spring(duration: 0.25, bounce: 0.2), value: state.timerMenu)
            .offset(x: -135)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func tiles(shelf: Bool) -> some View {
        // Told apart by what they do, not by place: scrolling drops tiles off the ends and the rest must stay themselves.
        ForEach(Array(state.zones.enumerated()).filter { ($0.element.frame.minY < Layout.box.minY) == shelf }, id: \.element.id) { i, z in
            let here = !state.away || still
            ZoneView(zone: z, active: state.activeZone == i, levels: state.levels, shelf: shelf, onBlack: state.bare, clicked: state.clicked.map { z.kind == .button($0) } == true, playing: state.playing())
                .frame(width: z.frame.width, height: z.frame.height)
                .opacity(shelf && state.timerMenu && z.kind != .button(.timer) ? 0.5 : 1)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if case .slider(let s) = z.kind { state.slide(s, min(1, max(0, 1 - Double(v.location.y / z.frame.height)))) }
                    }
                    .onEnded { v in
                        // The part of a tile cut off at the shelf's end takes no clicks.
                        if case .button(let a) = z.kind, CGRect(origin: .zero, size: z.frame.size).contains(v.location),
                           (0...Layout.size.width).contains(z.frame.minX + v.location.x) { state.press(a) }
                    })
                // The shelf's tiles arrive one just after another.
                .offset(y: shelf && !here ? 12 : 0)
                .animation(here && !still ? .smooth(duration: 0.22).delay(Double(max(i - 2, 0)) * 0.02) : nil, value: here)
                .position(x: z.frame.midX, y: z.frame.midY)
        }
    }

    private func dots(_ count: Int, _ current: Int, _ pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                Circle().fill(.white.opacity(i == current ? 1 : 0.35)).frame(width: 6, height: 6)
                    .padding(4).contentShape(Rectangle()).onTapGesture { pick(i) }
            }
        }
    }
}

/// The gesture trackpad as drawn in Figma: rows of dots and a line of help.
private struct GestureSurface: View {
    private static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    private static let row = Icons.load("gesture-dots")   // 580 × 10

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(Store.shared.config.opacity)
            VStack(spacing: 0) {
                if let row = Self.row { ForEach(0..<38, id: \.self) { _ in Image(nsImage: row).frame(width: 580, height: 10) } }
            }
            .frame(width: 580, height: 380, alignment: .top)
            .frame(maxHeight: .infinity)
            .offset(x: 3.5, y: 0.5)
            Text("Draw a shape or swipe two fingers").font(Theme.font(12)).foregroundStyle(Color(white: 2.0 / 3)).frame(height: 18).padding(.bottom, 19)
        }
        .clipShape(Self.shape)
        .overlay(Self.shape.strokeBorder(Color(white: 91.0 / 255), lineWidth: 1.5))
        .accessibilityElement()
        .accessibilityLabel("Gesture trackpad. Draw a gesture or swipe two fingers to do an action.")
    }
}

/// A soft light under the finger. Its own view, so a moving finger redraws nothing else.
private struct FingerGlow: View {
    var state: PadState
    @State private var at = CGPoint.zero
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [.white.opacity(0.35), .white.opacity(0.1), .clear], center: .center, startRadius: 0, endRadius: 40))
            .frame(width: 80, height: 80)
            .opacity(state.finger == nil || state.timerMenu ? 0 : 1)   // with the list open, the trackpad is the list
            .animation(still ? nil : .easeOut(duration: 0.2), value: state.finger == nil)
            .position(at)   // outside the animation: it keeps up with the finger
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: state.finger, initial: true) {
                if let p = state.finger { at = Layout.point(p) }
            }
    }
}

/// A finger's path, from trackpad coordinates.
private struct StrokeLine: Shape {
    let points: [CGPoint]
    func path(in _: CGRect) -> Path {
        var path = Path()
        let pts = points.map(Layout.point)
        if let first = pts.first { path.move(to: first); pts.dropFirst().forEach { path.addLine(to: $0) } }
        return path
    }
}

/// A recognised line swells and fades; one that means nothing turns red and shakes.
private struct StrokeEndView: View {
    let end: StrokeEnd
    @State private var gone = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        StrokeLine(points: end.points)
            .stroke(end.matched ? Color.yellow : .red, style: StrokeStyle(lineWidth: end.matched && gone && !still ? 12 : 4, lineCap: .round, lineJoin: .round))
            .brightness(end.matched && gone ? 0.4 : 0)
            .modifier(Shake(t: gone && !end.matched && !still ? 1 : 0))
            .opacity(gone ? 0 : 1)
            .allowsHitTesting(false)
            .onAppear { withAnimation(.easeIn(duration: 0.35)) { gone = true } }
    }
}

private struct Shake: GeometryEffect {
    var t: Double
    var animatableData: Double { get { t } set { t = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: sin(t * .pi * 6) * 10, y: 0)) }
}

/// A feature takes the pad's place: its window where the pad was, its exit above it.
private struct ScreenWindow<Accessory: View, Content: View>: View {
    var state: PadState
    var gap: CGFloat = 8   // between the pills and the window
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        let box = Layout.box
        ZStack(alignment: .topLeading) {
            HStack {
                PillButton { state.closeScreen() }
                Spacer()
                accessory()
            }
            .frame(width: 520, height: 32)
            .offset(x: (box.width - 520) / 2, y: box.minY - 32 - gap)
            content()
                .frame(width: box.width, height: box.height)
                .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
                .offset(y: box.minY)
        }
        .frame(width: Layout.size.width, height: Layout.size.height, alignment: .topLeading)
    }
}

struct Pill<Content: View>: View {
    var height: CGFloat = 26
    var padding: CGFloat = 10
    var fill = Color.black
    @ViewBuilder var content: () -> Content
    var body: some View { content().foregroundStyle(.white).padding(.horizontal, padding).frame(height: height).background(fill, in: Capsule()) }
}

/// The pill buttons above a feature. As made, it is the see-through "Esc to exit" of the top left.
struct PillButton: View {
    var title = "Esc to exit"
    var k: CGFloat = 1
    var color = Color.white
    var fill = Color.black.opacity(0.5)   // only the fill is see-through
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Pill(height: 32 * k, padding: 12 * k, fill: fill) { Text(title).font(Theme.font(14 * k, .medium)).foregroundStyle(color) }
        }
        .buttonStyle(.plain)
    }
}

/// The back of the pad with something to fill in: "Esc to exit" and Save above a black card.
struct FormCard<Content: View>: View {
    var k: CGFloat = 1   // the pills and the card's corners follow the pad; the fields do not
    var saveTitle = "Save"
    var canSave = true
    let done: () -> Void
    let save: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 8 * k) {
            HStack {
                PillButton(k: k, action: done).keyboardShortcut(.cancelAction)
                Spacer()
                PillButton(title: saveTitle, k: k, fill: .black, action: save)
                    .keyboardShortcut(.defaultAction).disabled(!canSave)
            }
            .frame(width: 520 * k, height: 32 * k)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(.black)
                .clipShape(RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onExitCommand(perform: done)
    }
}

private struct ScorePill: View {
    let game: Runner
    var body: some View {
        // Every hundred the score blinks.
        let blink = game.score >= 100 && game.score % 100 < 15 && !game.over && game.score % 6 >= 3
        Pill(height: 32, padding: 8) {
            HStack(spacing: 10) {
                Text(String(format: "HI %05d", max(game.best, game.score))).foregroundStyle(Color(red: 152 / 255, green: 150 / 255, blue: 138 / 255))
                Text(String(format: "%05d", game.score)).foregroundStyle(Color(red: 207 / 255, green: 204 / 255, blue: 193 / 255)).opacity(blink ? 0 : 1)
            }
            .font(.system(size: 18, weight: .bold, design: .monospaced))
        }
    }
}

/// The lengths to pick from, beside the Timer button.
struct TimerList: View {
    var state: PadState
    @Namespace private var glide
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 9) {
            ForEach(Layout.presets, id: \.self) { m in row(.start(m)) { Text(Countdown.text(Double(m) * 60)) } }
            HStack(spacing: 0) {
                part(.less, "Five minutes less") { Image(systemName: "minus") }
                part(.start(state.minutes), "Start \(state.minutes) minutes") { Text(Countdown.text(Double(state.minutes) * 60)) }
                part(.more, "Five minutes more") { Image(systemName: "plus") }
            }
            .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .font(Theme.font(16, .medium))
        .foregroundStyle(.white)
        .frame(width: 123)
        .animation(still ? nil : .snappy(duration: 0.16), value: state.timerChoice)
    }

    /// The one highlight, which moves to whatever is under the finger.
    @ViewBuilder private func highlight(_ on: Bool, radius: CGFloat) -> some View {
        if on { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.accentColor.opacity(0.8)).matchedGeometryEffect(id: "lit", in: glide) }
    }

    private func row(_ choice: TimerChoice, @ViewBuilder label: () -> some View) -> some View {
        Button { state.pick(choice) } label: {
            label().frame(width: 123, height: 32)
                .background(highlight(state.timerChoice == choice, radius: 16))
                .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// One third of the last row. A preset of the same length must not light up with it.
    private func part(_ choice: TimerChoice, _ name: String, @ViewBuilder label: () -> some View) -> some View {
        let lit = state.timerChoice == choice && !(choice == .start(state.minutes) && Layout.presets.contains(state.minutes))
        return Button { state.pick(choice) } label: {
            label().frame(maxWidth: .infinity).frame(height: 32)
                .background(highlight(lit, radius: choice == .less || choice == .more ? 12 : 4))
                .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: choice == .less || choice == .more ? 12 : 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(width: choice == .less || choice == .more ? 30 : 63)
        .accessibilityLabel(name)
    }
}

struct ZoneView: View {
    let zone: Zone
    let active: Bool
    let levels: [Dial: Double]
    var shelf = false
    var onBlack = false   // over the welcome window, where the shelf's usual black would not show
    var clicked = false
    var playing = false
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var bumps = 0   // times a slider has run into an end
    // Figma rounds the upper row's tiles more than those inside the pad.
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: shelf ? 28 : 16, style: .continuous) }
    private static let blue = Color(red: 0.133, green: 0.482, blue: 1)

    var body: some View {
        ZStack(alignment: .bottom) {
            shape.fill(clicked ? Color.accentColor.opacity(0.9) : active ? Color.accentColor.opacity(0.45) : Color.white.opacity(shelf ? 0 : 0.15))
                .animation(still ? nil : .easeOut(duration: 0.12), value: active)
            if case .slider(let s) = zone.kind {
                let level = levels[s] ?? 0
                Self.blue.opacity(active ? 0.8 : 0.5).frame(height: zone.frame.height * level).clipShape(shape)
                    .animation(still ? nil : .easeOut(duration: 0.12), value: active)
                    .animation(still ? nil : .linear(duration: 0.08), value: level)   // evens out the touch frames
                VStack(spacing: 6) {
                    icon(Icons.template(s == .brightness ? "pad-brightness" : "pad-volume", 32))
                        .keyframeAnimator(initialValue: 1.0, trigger: bumps) { view, k in view.scaleEffect(k) } keyframes: { _ in
                            CubicKeyframe(1.2, duration: 0.1); CubicKeyframe(1, duration: 0.15)
                        }
                    Text("\(Int(level * 100))%").font(Theme.font(16, .medium)).monospacedDigit().frame(height: 24)
                        .contentTransition(.numericText(value: level))
                }
                .animation(still ? nil : .easeOut(duration: 0.12), value: Int(level * 100))
                .frame(maxHeight: .infinity)
                .onChange(of: level <= 0 || level >= 1) { _, ended in if ended && !still { bumps += 1 } }
            } else if case .button(let a) = zone.kind {
                VStack(spacing: 4) {
                    if let icon = a.appIcon { Image(nsImage: icon).resizable().frame(width: 44, height: 44) }
                    else { icon(a == .playPause && playing ? Icons.template("pad-pause", 32) : a.icon(32)) }
                    Text(label(a)).font(Theme.font(12, .medium)).lineLimit(1).minimumScaleFactor(0.7).frame(height: 18).padding(.horizontal, 2)
                }
                .frame(maxHeight: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(a))
                .accessibilityAddTraits(.isButton)
            }
        }
        // The shelf has no pad behind it: its tiles take the pad's own dark fill, as in Figma.
        .background(shelf ? onBlack ? Theme.line : Color.black.opacity(Store.shared.config.opacity) : .clear, in: shape)
        .foregroundStyle(.white)
        .scaleEffect(clicked && !still ? 0.96 : 1)
        .animation(still ? nil : clicked ? .smooth(duration: 0.09) : .spring(duration: 0.26, bounce: 0.45), value: clicked)
    }

    /// The play tile says what a click will do, as Figma does; elsewhere it is "Play / Pause".
    private func label(_ a: ActionSpec) -> String { a == .playPause ? (playing ? "Pause" : "Play") : zone.title }

    /// The Figma icon, or the tile's SF Symbol where the design has none (or in a bare `swift run`).
    @ViewBuilder private func icon(_ image: NSImage?) -> some View {
        if let image { Image(nsImage: image).frame(width: 32, height: 32) }
        else { Image(systemName: zone.symbol).font(.system(size: 26)).frame(height: 32) }
    }
}

/// The window's content: the pad at the user's size, with room on both sides so the timer's list can hang off the left.
private struct PadWindowView: View {
    var state: PadState
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let s = state.scale, width = (Layout.size.width + 2 * Overlay.margin) * s, height = (Layout.size.height + Overlay.headroom) * s
        let here = !state.away || still
        ZStack(alignment: .bottom) {
            PadView(state: state)
                .onChange(of: state.secret) { state.setPrivate(state.secret) }
                .scaleEffect(here ? 1 : 0.96, anchor: .bottom)   // from the bottom: the window has no room below
                .animation(here && !still ? .spring(duration: 0.28, bounce: 0.2) : nil, value: here)
                .padding(.horizontal, Overlay.margin)
                .padding(.top, Overlay.headroom)
                .scaleEffect(s)
                .frame(width: width, height: height)
            if state.screen == .chat {
                ChatView(k: s) { state.closeScreen() }
            } else if state.screen == .snippets {
                SnippetsView(k: s, close: { state.closeScreen() }, insert: { state.insertSnippet($0) })
            } else if state.screen == .taskForm {
                TasksView(k: s, adding: true) { state.closeForm() }   // the same size as the list it came from
            } else if case .notesForm(let note) = state.screen {
                NotesView(k: s, adding: true, editing: note) { state.closeForm() }
            } else if state.formUp {
                back.frame(width: max(Layout.box.width * s, 440), height: max(Layout.box.height * s, 260) + 40 * s)   // 40: the pills above
            }
        }
        .frame(width: width, height: height)
        .rotation3DEffect(.degrees(state.flip), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
    }

    @ViewBuilder private var back: some View {
        switch state.screen {
        case .cardForm(let card): CardForm(editing: card, k: state.scale) { state.closeForm() }
        case .contactForm: ContactForm(k: state.scale) { state.closeForm() }
        default: EmptyView()
        }
    }
}

/// The pad's panel: it only takes the keyboard while there is something to type into.
private final class PadWindow: NSPanel {
    var typing = false
    override var canBecomeKey: Bool { typing }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // ⌘C, ⌘V and ⌘A come from the (unseen) Edit menu, which must be asked while another app is in front.
        super.performKeyEquivalent(with: event) || (typing && NSApp.mainMenu?.performKeyEquivalent(with: event) == true)
    }
}

/// The panel never becomes key except for typing, so the first click has to count.
final class Overlay {
    static let margin = 135.0
    static let headroom = 93.0   // for the mascot, which sits above the shelf
    private let panel: PadWindow
    private let state: PadState

    init(state: PadState) {
        self.state = state
        state.away = true
        panel = PadWindow(contentRect: NSRect(origin: .zero, size: Layout.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false      // it would outline the loose tiles
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // Made once: replacing it on every touch frame would cancel a drag in progress.
        panel.contentView = FirstClickHostingView(rootView: PadWindowView(state: state).font(Theme.font(13)))
        state.pointer = { [weak panel, weak state] in
            guard let panel, let state, state.scale > 0 else { return nil }
            let m = NSEvent.mouseLocation, f = panel.frame
            return CGPoint(x: (m.x - f.minX) / state.scale - Overlay.margin, y: (f.maxY - m.y) / state.scale - Overlay.headroom)
        }
        state.setPrivate = { [weak self] in self?.setPrivate($0) }
    }

    /// Is this screen point on the visible pad or the timer's list? The room beside them does not count.
    func contains(_ p: NSPoint) -> Bool {
        let f = panel.frame, s = state.scale
        let list = NSRect(x: f.minX, y: f.maxY - (Self.headroom + 155) * s, width: 123 * s, height: 155 * s)
        let pad = NSRect(x: f.minX + Self.margin * s, y: f.minY, width: Layout.size.width * s, height: Layout.size.height * s)
        let perch = NSRect(x: pad.minX, y: pad.maxY, width: pad.width, height: Mascot.size.height * s)   // the mascot, above the shelf
        return panel.isVisible && (pad.contains(p) || perch.contains(p) || (state.timerMenu && list.contains(p)))
    }

    /// Is this screen point over the dashed box that stands for the trackpad?
    func boxContains(_ p: NSPoint) -> Bool {
        let f = panel.frame, s = state.scale
        return panel.isVisible && NSRect(x: f.minX + Self.margin * s, y: f.minY, width: Layout.size.width * s, height: Layout.box.height * s).contains(p)
    }

    /// Is this screen point over the shelf, where a scroll moves it?
    func shelfContains(_ p: NSPoint) -> Bool {
        let f = panel.frame, s = state.scale
        let row = NSRect(x: f.minX + Self.margin * s, y: f.minY + (Layout.size.height - 89) * s, width: Layout.size.width * s, height: 89 * s)
        return panel.isVisible && !state.busy && !state.gesturing && row.contains(p)
    }

    /// Keeps the pad out of screenshots and shares while it shows something secret. Newer capture APIs may ignore this.
    func setPrivate(_ on: Bool) { panel.sharingType = on ? .none : .readOnly }

    /// Lets the pad take the keyboard while the card form is up, without bringing ASAP in front of the app being used.
    func setTyping(_ on: Bool) {
        guard panel.typing != on else { return }
        panel.typing = on
        // Menus and the colour picker open below the screen-saver level, so the pad comes down while there is a form.
        panel.level = on ? NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1) : .screenSaver
        if !on, NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
        if on { NSColorPanel.shared.hidesOnDeactivate = false }   // ASAP is never the app in front
        if on { panel.makeKey() }
        else if panel.isVisible { panel.orderOut(nil); panel.orderFrontRegardless() }   // hands the keyboard back
    }

    func show() {
        let c = Store.shared.config
        let screen = NSScreen.main?.visibleFrame
        let wide = Layout.size.width + 2 * Self.margin
        var s: Double = c.scale * Layout.zoom
        if let f = screen { s = min(s, Double(f.width) / wide, (Double(f.height) - 16) / (Double(Layout.size.height) + Self.headroom)) }
        if let anchor = state.anchor { s = anchor.width / Layout.size.width }
        if state.formUp { s = max(s, 0.6) }   // the back has a smallest size
        state.scale = s
        panel.setContentSize(NSSize(width: wide * s, height: (Layout.size.height + Self.headroom) * s))
        if let f = screen {
            var x: CGFloat = f.midX - wide * s / 2
            if c.placement == .left { x = f.minX }
            if c.placement == .right { x = f.maxX - (wide - Self.margin) * s - 40 }
            panel.setFrameOrigin(state.anchor.map { NSPoint(x: $0.midX - wide * s / 2, y: $0.minY) } ?? NSPoint(x: x, y: f.minY + 16))
        }
        panel.presentMacPadPanel()
        if !state.shown { state.shown = true }
        // A turn later, so the pad is drawn small once before it grows.
        if state.away { DispatchQueue.main.async { [panel, state] in if panel.isVisible { state.away = false } } }
    }

    func hide() { panel.orderOut(nil); state.shown = false; state.away = true }
}
