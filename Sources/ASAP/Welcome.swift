import ApplicationServices
import AVFoundation
import Contacts
import SwiftUI

/// First run: hello, the permissions, a try on the real pad, then done.
@Observable final class Onboarding {
    enum Step: CaseIterable { case welcome, permissions, tryIt, done }
    /// What the person can do on the pad. The Controller reports each as it happens.
    enum Try: CaseIterable { case hold, lock, slide, click, scroll, gesture }

    var step = Step.welcome
    var tried: Set<Try> = [] { didSet { if let done = picked, tried.contains(done) { picked = nil } } }   // on to the next one
    var permitted = false
    /// The lesson clicked in the list, which the bubble then talks about. Clicking does not tick it off.
    var picked: Try?

    /// What Mr. ASAP says while trying the pad: about the picked lesson, else whatever is still to be tried.
    static func line(tried: Set<Try>, picked: Try? = nil, key: String) -> String {
        switch picked ?? Try.allCases.first(where: { !tried.contains($0) }) {
        case .hold: "Hold \(key) to bring me up."
        case .lock: "Tap \(key) twice. I'll stay."
        case .slide: "Slide an edge up or down."
        case .click: "Press a button right down."
        case .scroll: "Swipe anywhere on the pad."
        case .gesture: "Now draw me a big O."
        case nil: "You're a natural!"
        }
    }

    private static let key = "onboarded"

    /// Only a first install gets the welcome. Decided once and kept, as the first launch itself writes the settings file.
    /// Ask before anything touches `Store`.
    static func due(in defaults: UserDefaults = .standard, hasSettings: Bool) -> Bool {
        if defaults.object(forKey: key) == nil {
            defaults.set(hasSettings || defaults.object(forKey: "usage.share") != nil, forKey: key)
        }
        return !defaults.bool(forKey: key)
    }

    static func done(in defaults: UserDefaults = .standard) { defaults.set(true, forKey: key) }
}

/// The welcome window's content, drawn at Figma's `size`. Every position and type style here is the design's.
struct WelcomeView: View {
    static let size = CGSize(width: 1079, height: 724)

    var model: Onboarding
    var pad: PadState                   // the real pad's, for its levels and whether it is up
    var usage: UsageSwitch?
    var spotify: (allowed: () -> Bool, ask: () -> Void)?   // nil when macOS would not ask about it
    var scale = 1.0                     // less than 1 on a screen too small for the design
    var anchor: (CGRect?) -> Void = { _ in }   // where the real pad should come up, in this view's window
    var openPane: (String) -> Void = { _ in }
    var unlockPad: () -> Void = {}   // a pad locked in the lesson would follow them and cover the buttons
    var close: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var still
    @State private var preview = PadState()
    @State private var privacy = false
    @State private var sharing = false
    @State private var asked = false            // the Accessibility switch was clicked: say what to do over there
    @State private var camera = false
    @State private var contacts = false
    @State private var screen = false
    @State private var controls = false        // Spotify may be controlled

    private var key: String { Store.shared.config.holdKey.title }
    private var gestureKey: String { Store.shared.config.gestureCombo.title }
    private static let green = Color(red: 0x40 / 255, green: 0xB9 / 255, blue: 0x8F / 255)
    private static let grey = Color(white: 0x8E / 255)

    var body: some View {
        ZStack {
            Color.black
            Group {
                switch model.step {
                case .welcome: welcome
                case .permissions: permissions
                case .tryIt: tryIt
                case .done: allSet
                }
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .id(model.step)
            .transition(still ? .opacity : .asymmetric(insertion: .offset(y: 18).combined(with: .opacity), removal: .opacity))
            helpButton.position(x: 1046, y: 26)
        }
        .animation(.smooth(duration: 0.4), value: model.step)
        .frame(width: Self.size.width, height: Self.size.height)
        .foregroundStyle(.white)
        .scaleEffect(scale)
        .frame(width: Self.size.width * scale, height: Self.size.height * scale)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.step) { _, step in
            unlockPad()
            if step == .done { Onboarding.done() }   // quitting from here must not bring the welcome back
        }
    }

    // MARK: Welcome

    private var welcome: some View {
        ZStack(alignment: .topLeading) {
            WelcomeMascot()
                .entrance(0.05, from: .init(width: 0, height: 26))
                .onTapGesture { Mascot.asap.playSound() }
                .position(x: 435.25 + 90, y: 221.51 + 74.73)
            ZStack(alignment: .topLeading) {
                Art("onboarding-w-bubble-tail").place(CGRect(x: -8, y: -8, width: 175.36, height: 111.16))
                Art("onboarding-w-bubble").place(CGRect(x: -3, y: -3, width: 165.35, height: 101.14))
            }
            .frame(width: 159.36, height: 95.125, alignment: .topLeading)
            .accessibilityElement()
            .accessibilityLabel("Hi there! I am Mr. ASAP. Let’s get you set up.")
            .entrance(0.45, scale: 0.3, anchor: .bottomLeading)
            .offset(x: 582, y: 130)
            VStack(spacing: 0) {
                text("Welcome to ASAP", 40, .bold, 60).entrance(0.2)
                text("“ASAP your Mac.”", 20, .medium, 30).foregroundStyle(Theme.detail).entrance(0.3)
            }
            .frame(width: Self.size.width)
            .offset(y: 402.97)
            button("Get Started") { model.step = .permissions }
                .keyboardShortcut(.defaultAction)
                .entrance(0.4)
                .frame(width: Self.size.width)
                .offset(y: 530.97)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    // MARK: Permissions

    private var permissions: some View {
        ZStack {
            VStack(spacing: 24) {
                VStack(spacing: 0) {
                    text("Essential Permissions", 34, .bold, 51)
                    text("Only Accessibility is required to continue.", 16, .medium, 24).foregroundStyle(Theme.detail)
                }
                .entrance(0.05)
                VStack(spacing: 8) {
                    permission("onboarding-perm-access", "Accessibility", "Required", "Detect \(key), control brightness and more.", on: model.permitted) {
                        asked = true
                        if !model.permitted { Controller.askPermission() }   // puts ASAP in the list
                        openPane("Privacy_Accessibility")
                    }
                    .entrance(0.15)
                    permission("onboarding-perm-camera", "Camera", "Optional", "See yourself in Quick Mirror.", on: camera) {
                        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                            AVCaptureDevice.requestAccess(for: .video) { _ in DispatchQueue.main.async { refresh() } }
                        } else {
                            openPane("Privacy_Camera")
                        }
                    }
                    .entrance(0.21)
                    permission("onboarding-perm-contacts", "Contacts", "Optional", "Pick your favorites.", on: contacts) {
                        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
                            CNContactStore().requestAccess(for: .contacts) { _, _ in DispatchQueue.main.async { refresh() } }
                        } else {
                            openPane("Privacy_Contacts")
                        }
                    }
                    .entrance(0.27)
                    permission("onboarding-perm-screen", "Screen Recording", "Optional", "Zoom in on pixels in Color Picker.", on: screen) {
                        if !screen { CGRequestScreenCaptureAccess() }   // macOS may want ASAP reopened before it counts
                        openPane("Privacy_ScreenCapture")
                    }
                    .entrance(0.33)
                    if let spotify {
                        permission("onboarding-perm-spotify", "Spotify", "Optional", "Show your songs in Music Cards.", on: controls) {
                            if !controls { spotify.ask() }
                            openPane("Privacy_Automation")
                        }
                        .entrance(0.39)
                    }
                    if asked && !model.permitted {
                        text(Self.permissionSteps.joined(separator: " "), 12, .regular, 18)
                            .foregroundStyle(Theme.detail).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            .transition(.opacity)
                    }
                }
                .animation(still ? nil : .smooth, value: asked && !model.permitted)
                button("Continue") { model.step = .tryIt }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.permitted)
                    .entrance(0.42)
            }
            .frame(width: 429)
            HStack(spacing: 0) {
                text("Local-only · Learn about ", 12, .regular, 18)
                Button { privacy = true } label: { text("privacy policy", 12, .regular, 18).underline().foregroundStyle(Theme.text) }
                    .buttonStyle(.plain)
                    .popover(isPresented: $privacy) { privacyNote }
            }
            .foregroundStyle(Theme.detail)
            .position(x: Self.size.width / 2, y: 691)
        }
        .onAppear(perform: refresh)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in refresh() }   // granted over in System Settings
    }

    private func refresh() {
        contacts = CNContactStore.authorizationStatus(for: .contacts) == .authorized
        screen = CGPreflightScreenCaptureAccess()
        controls = spotify?.allowed() ?? false
        camera = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    }

    /// Apple renamed the pane, and from 27.3 it works differently.
    private static var permissionSteps: [String] {
        let pane = Controller.permissionPane
        let add = pane == "System & App Protection Override"
            ? "Click +, choose ASAP, then click the grey “Override System Protections” button."
            : "Turn on ASAP in the list. If it isn't there, click + and choose it."
        return ["In System Settings, open Privacy & Security → \(pane).", add]
    }

    private func permission(_ icon: String, _ name: String, _ need: String, _ detail: String, on: Bool, act: @escaping () -> Void) -> some View {
        Toggle(isOn: Binding(get: { on }, set: { _ in act() })) {
            HStack(spacing: 12) {
                SVGIcon(name: icon).frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 0) {
                    (Text("\(name) ").font(Theme.font(16, .medium)) + Text(need).font(Theme.font(12)).foregroundStyle(Self.grey))
                        .frame(minHeight: 24)
                    text(detail, 12, .regular, 18).foregroundStyle(Theme.detail)
                }
            }
        }
        .toggleStyle(SettingsSwitch(name: name))
        .padding(.horizontal, 16).padding(.vertical, 12)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line))
    }

    private var privacyNote: some View {
        VStack(alignment: .leading, spacing: 12) {
            text("What stays on your Mac", 14, .bold, 21)
            Text(usage?.note ?? "Nothing about how you use ASAP is sent anywhere.").font(Theme.font(12)).fixedSize(horizontal: false, vertical: true)
            if let usage {
                Toggle(isOn: Binding(get: { sharing }, set: { sharing = $0; usage.set($0) })) {
                    text("Share anonymous usage", 12, .medium, 18)
                }
                .toggleStyle(SettingsSwitch(name: "Share anonymous usage"))
            }
        }
        .padding(16)
        .frame(width: 300)
        .onAppear { sharing = usage?.isOn() ?? false }
    }

    // MARK: Try it

    private var tryIt: some View {
        let all = model.tried.count == Onboarding.Try.allCases.count
        return ZStack(alignment: .topLeading) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {   // six lessons stay clear of the mascot above
                    ForEach(Array(Onboarding.Try.allCases.enumerated()), id: \.element) { i, item in
                        lesson(item).entrance(0.1 + Double(i) * 0.06)
                    }
                }
                .padding(16)
                .frame(width: 445, alignment: .leading)
                tryCard.entrance(0.1)
            }
            .frame(width: 1015, height: 555, alignment: .bottom)
            .offset(x: 32, y: 84.5)
            guide.offset(x: 32, y: 84.5)
            // Where the real pad comes up: over the card, on every step.
            Color.clear
                .frame(width: 520, height: Layout.size.height * 520 / Layout.size.width)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { anchor($0) }
                .onDisappear { anchor(nil) }
                .position(x: 770, y: 361.1)
                .allowsHitTesting(false)
            HStack(spacing: 20) {
                Button { model.step = .permissions } label: {
                    HStack(spacing: 4) {
                        SVGIcon(name: "onboarding-back").frame(width: 20, height: 20)
                        text("Back", 16, .medium, 24)
                    }
                }
                .buttonStyle(SettingsPressStyle())
                Spacer()
                Button { model.step = .done } label: { text("Skip", 16, .bold, 24).padding(.horizontal, 16).padding(.vertical, 8) }
                    .buttonStyle(SettingsPressStyle())
                button("Continue") { model.step = .done }.disabled(!all)
            }
            .foregroundStyle(Theme.detail)
            .padding(.horizontal, 40)
            .frame(width: Self.size.width, height: 40)
            .offset(y: 724 - 32 - 40)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    /// Mr. ASAP and what he says, over the lessons. He hops each time one is ticked off.
    private var guide: some View {
        let line = Onboarding.line(tried: model.tried, picked: model.picked, key: key)
        return ZStack(alignment: .topLeading) {
            Art(model.tried.isEmpty ? "onboarding-t-mascot-unchecked" : "onboarding-t-mascot")
                .place(CGRect(x: 134, y: 70, width: 128.89, height: 120))
                .keyframeAnimator(initialValue: 0.0, trigger: model.tried.count) { view, y in view.offset(y: still ? 0 : y) } keyframes: { _ in
                    CubicKeyframe(-16, duration: 0.18)
                    SpringKeyframe(0, duration: 0.4, spring: .bouncy)
                }
                .entrance(0.1, from: .init(width: 0, height: 20))
            ZStack(alignment: .topLeading) {
                Art("onboarding-t-bubble-shadow").place(CGRect(x: -8, y: -8, width: 157.52, height: 85.98))
                Art("onboarding-t-bubble").place(CGRect(x: -3, y: -3, width: 147.52, height: 75.95))
                Text(line).font(Theme.font(14, .bold)).foregroundStyle(.black).lineSpacing(3).minimumScaleFactor(0.75)
                    .frame(width: 110, height: 44, alignment: .leading)
                    .offset(x: 12.52, y: 8)
            }
            .frame(width: 141.5, height: 69.9, alignment: .topLeading)
            .keyframeAnimator(initialValue: 1.0, trigger: line) { view, k in view.scaleEffect(still ? 1 : k, anchor: .bottomLeading) } keyframes: { _ in
                CubicKeyframe(0.9, duration: 0.08)
                SpringKeyframe(1, duration: 0.35, spring: .bouncy)
            }
            .entrance(0.35, scale: 0.3, anchor: .bottomLeading)
            .offset(x: 239, y: 0)
        }
        .frame(width: 445, height: 200, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func lesson(_ item: Onboarding.Try) -> some View {
        let done = model.tried.contains(item)
        let (head, detail): (String, String) = switch item {
        case .hold: ("Hold \(key)", "The pad appears on screen.")
        case .lock: ("Tap \(key) twice", "The pad stays up on its own. Tap twice again to release it.")
        case .slide: ("Slide a finger up or down an edge", "Left is brightness, right is volume.")
        case .click: ("Press down on a button", "Or double-tap it. Esc closes what opens.")
        case .scroll: ("Swipe two fingers sideways anywhere on the pad", "There are more features on the shelf.")
        case .gesture: ("Press \(gestureKey) and draw an O", "An O opens Mirror. Esc exits.")
        }
        return Button { model.picked = item } label: {
            HStack(spacing: 16) {
                SVGIcon(name: done ? "onboarding-done" : "onboarding-todo").frame(width: 24, height: 24)
                    .keyframeAnimator(initialValue: 1.0, trigger: done) { view, k in view.scaleEffect(still ? 1 : k) } keyframes: { _ in
                        CubicKeyframe(1.35, duration: 0.15)
                        SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                    }
                VStack(alignment: .leading, spacing: 0) {
                    text(head, 16, .medium, 24).foregroundStyle(done ? Self.green : .white)
                    text(detail, 12, .regular, 18).foregroundStyle(Theme.detail)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsPressStyle())
        .animation(still ? nil : .smooth, value: done)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : "Not done")
    }

    /// Empty until the pad has been brought up once (or a lesson clicked); then a still copy of it stands where the real one comes up.
    private var tryCard: some View {
        let k = 520 / Layout.size.width, height = Layout.size.height * k
        let filled = !model.tried.isEmpty || model.picked != nil
        return ZStack {
            if filled {
                PadView(state: preview)
                    .scaleEffect(k)
                    .frame(width: 520, height: height)
                    .scaleEffect(preview.away ? 0.9 : 1, anchor: .bottom)
                    .opacity(pad.shown || preview.away ? 0 : 1)
                    .animation(still ? nil : .spring(duration: 0.28, bounce: 0.2), value: preview.away)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            } else {
                SVGIcon(name: "onboarding-try-placeholder").frame(width: 40, height: 40).transition(.opacity)
            }
        }
        .frame(width: 554, height: 556.76)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line))
        .animation(still ? nil : .smooth(duration: 0.4), value: filled)
        .onAppear {
            preview.bare = true
            preview.zones = Layout.zones(buttons: Layout.row)
            preview.levels = pad.levels
        }
        .onChange(of: pad.levels) { preview.levels = pad.levels }
        .task(id: model.picked) { await demonstrate(model.picked) }
    }

    /// Acts a clicked lesson out on the still pad, using the real pad's own animations.
    private func demonstrate(_ item: Onboarding.Try?) async {
        let zones = Layout.zones(buttons: Layout.row)
        preview.zones = zones
        preview.away = false    // another lesson may have been clicked half way through
        preview.locked = false
        preview.activeZone = nil
        preview.levels = pad.levels
        preview.gesturing = item == .gesture
        preview.stroke = []
        guard let item, !still else { return }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        switch item {
        case .hold:
            preview.away = true
            await pause(0.6)
            preview.away = false
        case .lock:
            await pause(0.2)
            preview.locked = true
            await pause(1.6)
            preview.locked = false
        case .slide:
            preview.activeZone = zones.firstIndex { $0.kind == .slider(.volume) }
            for level in Array(stride(from: 0.2, through: 0.9, by: 0.05)) + Array(stride(from: 0.9, through: 0.55, by: -0.05)) where !Task.isCancelled {
                preview.levels[.volume] = level
                await pause(0.05)
            }
            preview.activeZone = nil
        case .click:
            let tile = zones.firstIndex { $0.kind == .button(.playPause) }
            for _ in 0..<2 where !Task.isCancelled {
                preview.activeZone = tile
                await pause(0.25)
                preview.activeZone = nil
                await pause(0.25)
            }
        case .scroll:
            let far = min(Layout.maxShelfScroll, 3 * Layout.shelfPitch)
            for i in Array(0...30) + Array((0...30).reversed()) where !Task.isCancelled {
                preview.zones = Layout.zones(buttons: Layout.row, shelfScroll: far * (1 - cos(Double(i) / 30 * .pi)) / 2)
                await pause(0.025)
            }
        case .gesture:
            await pause(0.3)
            for i in 0...40 where !Task.isCancelled {
                let a = Double(i) / 40 * 2 * .pi
                preview.stroke.append(CGPoint(x: 0.5 - 0.2 * sin(a), y: 0.5 + 0.3 * cos(a)))
                await pause(0.025)
            }
            await pause(0.6)
            preview.stroke = []
        }
    }

    // MARK: All set

    private var allSet: some View {
        VStack(spacing: 40) {
            VStack(spacing: 33) {
                DoneMascot().entrance(0.05, scale: 0.7)
                VStack(spacing: 0) {
                    text("You’re all set.", 40, .bold, 60).entrance(0.2)
                    HStack(spacing: 8) {
                        SVGIcon(name: "onboarding-check").frame(width: 20, height: 20).entrance(0.55, scale: 0.2)
                        text("Running in background", 16, .medium, 24).foregroundStyle(Theme.detail)
                    }
                    .entrance(0.3)
                }
            }
            button("Close", size: 20, line: 30, fill: Theme.line, action: close).keyboardShortcut(.defaultAction).entrance(0.4)
        }
        .frame(width: 348)
    }

    // MARK: Pieces

    private var helpButton: some View {
        Link(destination: URL(string: "https://asapmac.com/help")!) { SVGIcon(name: "onboarding-help").frame(width: 24, height: 24) }
            .buttonStyle(SettingsPressStyle())
            .accessibilityLabel("Help")
    }

    private func text(_ string: String, _ size: CGFloat, _ weight: Font.Weight, _ line: CGFloat) -> some View {
        Text(string).font(Theme.font(size, weight)).frame(minHeight: line)
    }

    private func button(_ label: String, size: CGFloat = 16, line: CGFloat = 24, fill: Color = Theme.blue, action: @escaping () -> Void) -> some View {
        Button(action: action) { text(label, size, .bold, line) }.buttonStyle(WelcomeButton(fill: fill))
    }
}

private struct WelcomeButton: ButtonStyle {
    let fill: Color
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .brightness(hover && enabled ? 0.08 : 0)
            .opacity(enabled ? 1 : 0.5)
            .scaleEffect(still ? 1 : configuration.isPressed ? 0.96 : hover && enabled ? 1.03 : 1)
            .animation(.smooth(duration: 0.18), value: hover)
            .animation(.smooth(duration: 0.1), value: configuration.isPressed)
            .animation(.smooth(duration: 0.25), value: enabled)
            .onHover { hover = $0 }
    }
}

/// Fades, rises or grows into place a moment after its screen appears.
private struct Entrance: ViewModifier {
    let delay: Double, from: CGSize, scale: CGFloat, anchor: UnitPoint
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var here = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(here || still ? 1 : scale, anchor: anchor)
            .offset(here || still ? .zero : from)
            .opacity(here ? 1 : 0)
            .onAppear { withAnimation(.spring(duration: 0.55, bounce: 0.25).delay(still ? 0 : delay)) { here = true } }
    }
}

private extension View {
    func entrance(_ delay: Double, from: CGSize = .init(width: 0, height: 12), scale: CGFloat = 1, anchor: UnitPoint = .center) -> some View {
        modifier(Entrance(delay: delay, from: scale == 1 ? from : .zero, scale: scale, anchor: anchor))
    }

    /// Puts a piece of art where Figma has it, from its parent's top left corner.
    func place(_ r: CGRect) -> some View { frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }
}

/// One layer of an illustration, stretched to the frame it is given.
private struct Art: View {
    let name: String
    private static var cache: [String: NSImage] = [:]
    init(_ name: String) { self.name = name }

    var body: some View {
        if let image = Self.cache[name] ?? Icons.load(name) {
            Image(nsImage: image).resizable().accessibilityHidden(true).onAppear { Self.cache[name] = image }
        }
    }
}

/// Figma's 2 second loop: each step eased with the same curve.
private let ease = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.43, y: 0), endControlPoint: UnitPoint(x: 0.57, y: 1))

private struct Smiling: ViewModifier {
    let anchor: UnitPoint
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 1.0, repeating: !still) { view, k in view.scaleEffect(x: k, anchor: anchor) } keyframes: { _ in
            LinearKeyframe(1.043, duration: 0.55, timingCurve: ease)
            LinearKeyframe(1.022, duration: 0.51, timingCurve: ease)
            LinearKeyframe(1.039, duration: 0.32, timingCurve: ease)
            LinearKeyframe(1, duration: 0.62, timingCurve: ease)
        }
    }
}

/// Waving hello.
private struct WelcomeMascot: View {
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack(alignment: .topLeading) {
            Art("onboarding-w-body").place(CGRect(x: 0, y: 0, width: 146.25, height: 149.458))
            Art("onboarding-w-arm").frame(width: 50.5, height: 52.989)
                .keyframeAnimator(initialValue: 0.0, repeating: !still) { view, degrees in
                    view.rotationEffect(.degrees(degrees), anchor: UnitPoint(x: 0.188, y: 0.687))
                } keyframes: { _ in
                    LinearKeyframe(-25, duration: 0.39, timingCurve: ease)
                    LinearKeyframe(-3, duration: 0.40, timingCurve: ease)
                    LinearKeyframe(-23, duration: 0.38, timingCurve: ease)
                    LinearKeyframe(-3, duration: 0.37, timingCurve: ease)
                    LinearKeyframe(-7, duration: 0.19, timingCurve: ease)
                    LinearKeyframe(0, duration: 0.27, timingCurve: ease)
                }
                .offset(x: 129.5, y: 28.57)
            layer("v1", 6.7, 92.73, 57.5, 6.87)
            layer("v2", 2.21, 20.93, 1.71, 1.75)
            layer("v3", 60.88, 83.2, 36.37, 16.13)
            layer("v4", 6.33, 24.4, 24.5, 4.53)
            Art("onboarding-w-smile").modifier(Smiling(anchor: UnitPoint(x: 0.5, y: 0.368))).place(inset(41.26, 38.7, 43.57, 39.03))
            Art("onboarding-w-smile2").modifier(Smiling(anchor: UnitPoint(x: 0.573, y: -0.341))).place(inset(48.64, 44.96, 46.09, 43.62))
            layer("v5", 28.88, 54.15, 63.43, 34.87)
            layer("v6", 28.9, 34.6, 63.48, 54.42)
            layer("v7", 73.21, 48.14, 5.86, 31.33)
            layer("v8", 72.93, 33.17, 5.86, 46.37)
        }
        .frame(width: 180, height: 149.458, alignment: .topLeading)
    }

    /// Figma's inset percentages: top, right, bottom, left.
    private func inset(_ t: Double, _ r: Double, _ b: Double, _ l: Double) -> CGRect {
        CGRect(x: 1.8 * l, y: 1.49458 * t, width: 1.8 * (100 - l - r), height: 1.49458 * (100 - t - b))
    }

    private func layer(_ name: String, _ t: Double, _ r: Double, _ b: Double, _ l: Double) -> some View {
        Art("onboarding-w-\(name)").place(inset(t, r, b, l))
    }
}

/// Holding up the laptop that says it is running.
private struct DoneMascot: View {
    /// onboarding-set-0 … set-22, bottom layer first.
    private static let layers: [(Double, Double, Double, Double)] = [
        (0, 0, 200, 148.589), (3.61, 3.39, 192.882, 142.537), (8.45, 9.58, 122.423, 118.357),
        (65.73, 60.23, 39.434, 22.302), (73.86, 71.08, 20.225, 7.757),
        (93.69, 44.67, 16.367, 9.566), (60.53, 44.69, 16.189, 9.667), (114.55, 38.66, 79.242, 54.182), (114.55, 38.66, 79.242, 54.182),
        (128.18, 65.39, 23.275, 23.275), (129.63, 66.79, 20.485, 20.484), (133.24, 74.4, 13.774, 9.645), (139.6, 72.15, 5.299, 3.485),
        (133.74, 73.85, 5.222, 3.555), (51.81, 103.57, 36.669, 36.342), (51.93, 103.57, 20.587, 8.117), (78.51, 103.54, 36.835, 36.451),
        (78.51, 103.54, 20.744, 11.888), (130.37, 89.78, 33.706, 18.867), (116.09, 94.79, 26.353, 3.615), (97.18, 89.5, 16.241, 8.455),
        (168.24, 93.42, 18.299, 3.186), (103.39, 88.31, 8.797, 2.449),
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Self.layers.indices, id: \.self) { i in
                let (x, y, w, h) = Self.layers[i]
                let art = Art("onboarding-set-\(i)"), frame = CGRect(x: x, y: y, width: w, height: h)
                switch i {
                case 3: art.modifier(Smiling(anchor: UnitPoint(x: 0.5, y: 0.368))).place(frame)
                case 4: art.modifier(Smiling(anchor: UnitPoint(x: 0.573, y: -0.341))).place(frame)
                default: art.place(frame)
                }
            }
        }
        .frame(width: 200, height: 148.589, alignment: .topLeading)
    }
}
