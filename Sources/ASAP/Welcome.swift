import ApplicationServices
import SwiftUI

/// First run: the permission, a try on the real pad, then a few settings.
@Observable final class Onboarding {
    enum Step: Int, CaseIterable { case permission, tryIt, setup }
    /// What the person can do on the pad. The Controller reports each as it happens.
    enum Try: CaseIterable { case hold, slide, click, scroll, lock }

    var step = Step.permission
    var tried: Set<Try> = []
    var permitted = false { didSet { if permitted && step == .permission { step = .tryIt } } }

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

struct WelcomeView: View {
    var model: Onboarding
    var usage: UsageSwitch?
    var openSettings: () -> Void = {}
    var finish: () -> Void = {}

    @Bindable private var store = Store.shared
    @AppStorage("mascot") private var mascot = Mascot.asap
    @State private var sharing = false

    private var key: String { store.config.holdKey.title }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Step \(model.step.rawValue + 1) of \(Onboarding.Step.allCases.count)").font(.caption).foregroundStyle(.secondary)
            switch model.step {
            case .permission: permission
            case .tryIt: tryIt
            case .setup: setup
            }
        }
        .padding(24)
        .frame(width: 480, height: 540, alignment: .topLeading)
    }

    @ViewBuilder private var permission: some View {
        title("Welcome to ASAP", "Hold a key and your trackpad becomes a control pad. Let go and it's a trackpad again.")
        Text("macOS has to allow this first. ASAP uses the permission to see when you hold the key, and to keep the pointer still while you use the pad.")
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Self.permissionSteps.enumerated()), id: \.offset) { i, line in
                Text("\(i + 1). \(line)")
            }
        }
        Text("This window moves on by itself once it's allowed.").foregroundStyle(.secondary)
        Spacer()
        footer("Open System Settings", action: openSettings)
    }

    /// Apple renamed the pane, and from 27.3 it works differently.
    private static var permissionSteps: [String] {
        let pane = Controller.permissionPane
        let add = pane == "System & App Protection Override"
            ? ["Click +, choose ASAP, then click the grey “Override System Protections” button."]
            : ["Turn on ASAP in the list. If it isn't there, click + and choose it."]
        return ["Click Open System Settings below.", "Go to Privacy & Security → \(pane)."] + add
    }

    @ViewBuilder private var tryIt: some View {
        title("Try it", "Use your real trackpad. Each line ticks off as you do it.")
        row(.hold, "Hold \(key)", "The pad appears on screen.")
        row(.slide, "Slide a finger up or down an edge", "Left is brightness, right is volume.")
        row(.click, "Press down on a button", "A touch alone does nothing. Esc closes what opens.")
        row(.scroll, "Swipe two fingers sideways along the top", "There are more features on the shelf.")
        row(.lock, "Tap \(key) twice", "The pad stays up. Tap twice again to release it.")
        Spacer()
        footer(model.tried.count == Onboarding.Try.allCases.count ? "Continue" : "Skip") { model.step = .setup }
    }

    @ViewBuilder private var setup: some View {
        title("Make it yours", "You can change all of this later in Settings, from the menu bar icon.")
        Form {
            HoldKeyRow(key: $store.config.holdKey)
            Picker("Mascot", selection: $mascot) { ForEach(Mascot.allCases, id: \.self) { Text($0.title) } }
            Picker("Placement", selection: $store.config.placement) { ForEach(Config.Placement.allCases, id: \.self) { Text($0.rawValue.capitalized) } }.pickerStyle(.segmented)
            LoginToggle()
            if let usage {
                Section {
                    Toggle("Share anonymous usage", isOn: $sharing)
                } footer: {
                    Text(usage.note).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, -20)
        .onAppear { sharing = usage?.isOn() ?? false }
        footer("Done") { usage?.set(sharing); finish() }
    }

    private func title(_ head: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(head).font(.title.bold())
            Text(sub).foregroundStyle(.secondary)
        }
    }

    private func row(_ item: Onboarding.Try, _ head: String, _ sub: String) -> some View {
        let done = model.tried.contains(item)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(done ? Color.green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(head).font(.headline)
                Text(sub).font(.callout).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : "Not done")
    }

    private func footer(_ label: String, action: @escaping () -> Void) -> some View {
        HStack {
            Spacer()
            Button(label, action: action).keyboardShortcut(.defaultAction).controlSize(.large)
        }
    }
}
