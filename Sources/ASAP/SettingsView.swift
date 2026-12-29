import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// The settings window: a sidebar of pages.
struct SettingsView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Bindable var store = Store.shared
    let controller: Controller
    var usage: UsageSwitch?
    var feedback: (() -> Void)?     // nil when no form is set
    @AppStorage("settings.tab") private var tab = 0
    @AppStorage("settings.sidebarHidden") private var sidebarHidden = false
    @State private var server = ServerForm()    // kept here so a half-typed server survives a change of page

    private static let pages: [(tag: Int, title: String, icon: String)] = [
        (0, "General", "settings-general"), (2, "Gestures", "settings-gestures"), (3, "Snippets", "settings-snippets"),
        (5, "Widgets", "settings-widgets"), (6, "Servers", "settings-servers"),
    ]
    private static let repo = "https://github.com/samrat2825/asapmac"

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            page.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .transition(.opacity)
        }
        .animation(still ? nil : .smooth(duration: 0.22), value: sidebarHidden)
        .animation(still ? nil : .easeInOut(duration: 0.16), value: tab)
        .padding(.top, 52)   // under the title bar
        .frame(minWidth: 860, maxWidth: .infinity, minHeight: 520, maxHeight: .infinity)
        .foregroundStyle(.white)
        .tint(Theme.blue)
        .background(.black)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .onAppear { if !Self.pages.contains(where: { $0.tag == tab }) { tab = 0 } }   // tabs that are gone
    }

    @ViewBuilder private var page: some View {
        switch tab {
        case 2: GesturesTab(store: store, controller: controller)
        case 3: SnippetsTab(store: store)
        case 5: WidgetsTab(controller: controller)
        case 6: ServerSettings(form: $server, onChange: { controller.serverSettingsChanged() })
        default: GeneralTab(store: store, usage: usage)
        }
    }

    /// Open, icons and names. Closed, the icons alone, and the mascot opens it again.
    private var sidebar: some View {
        VStack(alignment: sidebarHidden ? .center : .leading, spacing: 18) {
            Button { sidebarHidden.toggle() } label: {
                // The mascot occupies the first 40 points of the wordmark.
                SVGIcon(name: "settings-wordmark")
                    .fixedSize()
                    .frame(width: sidebarHidden ? 40 : 109, height: 32, alignment: .leading)
                    .clipped()
                    .contentShape(Rectangle())
            }
            .buttonStyle(SettingsPressStyle())
            .accessibilityLabel(sidebarHidden ? "Show sidebar" : "Hide sidebar")
            .help(sidebarHidden ? "Show sidebar" : "Hide sidebar")
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Self.pages, id: \.tag) { p in
                    item(p.title, p.icon, selected: tab == p.tag) { tab = p.tag }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 12) {
                if let feedback { item("Share Feedback", "settings-share", inset: 6, action: feedback) }
                item("Report Bugs", "settings-bug", inset: 6) { open(Self.repo + "/issues/new") }
                item("Help", "settings-help", inset: 6) { open(Self.repo + "#readme") }
                if !sidebarHidden, let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    Text("ASAP v\(version)\(version.hasPrefix("0.") ? " (beta)" : "")").font(Theme.font(12)).foregroundStyle(Theme.dim).padding(6)
                }
            }
        }
        .padding(.leading, sidebarHidden ? 16 : 12).padding(.trailing, sidebarHidden ? 8 : 16).padding(.vertical, 12)
        .frame(width: sidebarHidden ? 64 : 235)
        .overlay(alignment: .trailing) { if !sidebarHidden { Theme.line.frame(width: 1).padding(.vertical, 12) } }
    }

    private func item(_ title: String, _ icon: String, selected: Bool = false, inset: CGFloat = 8, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                SVGIcon(name: icon).frame(width: 16, height: 16)
                if !sidebarHidden { Text(title).lineLimit(1).font(Theme.font(14, selected ? .medium : .regular)).foregroundStyle(selected ? .white : Theme.text) }
            }
            .padding(.horizontal, inset).padding(.vertical, 6).frame(minHeight: sidebarHidden ? 28 : 33)
            .frame(maxWidth: sidebarHidden ? nil : .infinity, alignment: .leading)
            .background(selected ? Theme.line : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsPressStyle())
        .accessibilityLabel(title).help(sidebarHidden ? title : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func open(_ link: String) { if let url = URL(string: link) { NSWorkspace.shared.open(url) } }
}

/// The "share usage" setting, handed in so this file needs no package. nil when there is nowhere to send to.
struct UsageSwitch {
    let isOn: () -> Bool   // read each time: the window is kept, so a copy would go stale
    let note: String
    let set: (Bool) -> Void
}

struct GeneralTab: View {
    @Bindable var store: Store
    let usage: UsageSwitch?
    @AppStorage("mascot") private var mascot = Mascot.asap
    @State private var sharing = false
    @State private var activationMore = false
    @State private var privacyMore = false

    var body: some View {
        SettingsPage {
            SettingsSection(title: "Activation") {
                SettingsCard {
                    HoldKeyRow(key: $store.config.holdKey, carded: true) {
                        AnyView(HStack(spacing: 8) {
                            Text("Hold shortcut key to show pad").font(Theme.font(12)).foregroundStyle(Theme.detail)
                            more("Show More", "Show Less", $activationMore)
                        })
                    }
                    if activationMore {
                        note("Hold to show the pad. Double-tap to lock it on, double-tap again to release. A locked pad can be clicked and dragged with the pointer.")
                    }
                }
            }
            SettingsSection(title: "Appearance") {
                SettingsCard {
                    SettingsRow(title: "Pet") {
                        HStack(spacing: 12) {
                            if mascot != .none {   // as it looks idle on the pad, at half size
                                Canvas { context, _ in mascot.draw(.sit, in: context) }
                                    .frame(width: Mascot.size.width, height: Mascot.size.height)
                                    .scaleEffect(0.5)
                                    .frame(width: Mascot.size.width / 2, height: Mascot.size.height / 2)
                                    .accessibilityHidden(true)
                            }
                            Dropdown(name: "Pet", selection: Binding(
                                get: { mascot },
                                set: { selected in
                                    mascot = selected
                                    selected.playSound()
                                }
                            ), options: Array(Mascot.allCases)) { $0.title }
                        }
                    }
                    SettingsDivider()
                    SettingsRow(title: "Placement") {
                        Dropdown(name: "Placement", selection: $store.config.placement, options: Array(Config.Placement.allCases)) { $0.rawValue.capitalized }
                    }
                    SettingsDivider()
                    SettingsRow(title: "Size") { PercentDropdown(name: "Size", value: $store.config.scale, range: 0.6...1.6) }
                    SettingsDivider()
                    SettingsRow(title: "Transparency") {
                        // Stored as opacity, so this is its other side.
                        PercentDropdown(name: "Transparency", value: Binding(get: { 1 - store.config.opacity }, set: { store.config.opacity = 1 - $0 }), range: 0...0.8)
                    }
                }
            }
            SettingsSection(title: "System") {
                SettingsCard {
                    LoginToggle().font(Theme.font(16, .medium)).toggleStyle(SettingsSwitch(name: "Launch at Login"))
                }
            }
            if let usage {
                SettingsSection(title: "Privacy") {
                    SettingsCard {
                        Toggle(isOn: Binding(get: { sharing }, set: { sharing = $0; usage.set($0) })) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Share anonymous usage").font(Theme.font(16, .medium))
                                HStack(spacing: 8) {
                                    Text("We use usage data to make our product better for you.").font(Theme.font(12)).foregroundStyle(Theme.detail)
                                    more("Learn More", "Show Less", $privacyMore, arrow: true)
                                }
                            }
                        }
                        .toggleStyle(SettingsSwitch(name: "Share anonymous usage"))
                        if privacyMore { note(usage.note) }
                    }
                }
            }
        }
        .onAppear { sharing = usage?.isOn() ?? false }
    }

    private func more(_ closed: String, _ opened: String, _ shown: Binding<Bool>, arrow: Bool = false) -> some View {
        Button { shown.wrappedValue.toggle() } label: {
            HStack(spacing: 4) {
                Text(shown.wrappedValue ? opened : closed).font(Theme.font(12, .medium))
                SVGIcon(name: arrow ? "settings-arrow" : "settings-chevron")   // the arrow points on, then back up
                    .rotationEffect(.degrees(!shown.wrappedValue ? 0 : arrow ? -90 : 180))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsPressStyle())
    }

    private func note(_ text: String) -> some View {
        Text(text).font(Theme.font(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }
}

struct LoginToggle: View {
    @State private var login = false

    var body: some View {
        Toggle("Launch at Login", isOn: Binding(get: { login }, set: setLogin))
            .onAppear { login = SMAppService.mainApp.status == .enabled }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { NSLog("ASAP: launch at login failed: \(error)") }
        login = SMAppService.mainApp.status == .enabled
    }
}

/// The + and − under a list, with room for the list's other controls after them.
struct ListBar<Extra: View>: View {
    var canAdd = true
    var canRemove: Bool
    let add: () -> Void
    let remove: () -> Void
    @ViewBuilder var extra: Extra

    var body: some View {
        HStack(spacing: 8) {
            Button(action: add) { Image(systemName: "plus").frame(width: 14, height: 19) }
                .disabled(!canAdd).accessibilityLabel("Add")
            Button(action: remove) { Image(systemName: "minus").frame(width: 14, height: 19) }
                .disabled(!canRemove).accessibilityLabel("Remove")
            extra
        }
        .buttonStyle(SettingsButton(size: 14))
    }
}

/// Shows the hold keys; "Change" takes whatever modifiers are pressed together, saved when they are let go.
struct HoldKeyRow: View {
    @Binding var key: HoldCombo
    var carded = false
    var caption: () -> AnyView = { AnyView(EmptyView()) }   // under the carded row's title
    @State private var monitor: Any?
    @State private var pressed: [HoldKey] = []   // the most held at once so far
    @State private var hint = HoldKeyRow.prompt
    private static let prompt = "Press 1 to 3 of ⌘, ⌥, ⌃, ⇧ and fn together, then let go. Esc cancels."

    private var shown: String { monitor == nil ? key.title : pressed.isEmpty ? "Waiting…" : HoldCombo(keys: pressed).title }

    var body: some View {
        if carded { card.onDisappear { stop() } } else { formRow }
    }

    @ViewBuilder private var card: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Shortcuts").font(Theme.font(16, .medium))
                caption()
            }
            Spacer()
            Text(shown).font(Theme.font(14, .bold)).outlined().accessibilityLabel("Hold keys \(shown)")
            if key != .standard {
                Button("Reset") { key = .standard; stop() }.buttonStyle(SettingsButton()).help("Back to \(HoldCombo.standard.title)")
            }
            Button(monitor == nil ? "Change" : "Cancel") { monitor == nil ? record() : stop() }.buttonStyle(SettingsButton(kind: .filled))
        }
        if monitor != nil { Text(hint).font(Theme.font(12)).foregroundStyle(Theme.dim) }
    }

    @ViewBuilder private var formRow: some View {
        LabeledContent("Hold keys") {
            Text(shown)
                .font(Theme.font(13, .semibold)).padding(.horizontal, 10).padding(.vertical, 3)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Button(monitor == nil ? "Change…" : "Cancel") { monitor == nil ? record() : stop() }
            if key != .standard { Button("Reset") { key = .standard; stop() }.help("Back to Right ⌘") }
        }
        .onDisappear { stop() }
        if monitor != nil { Text(hint).font(Theme.font(10)).foregroundStyle(.secondary) }
    }

    private func record() {
        pressed = []
        hint = Self.prompt
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { event in
            if event.type == .keyDown {
                if event.keyCode == 53 { stop() } else { hint = "Only ⌘, ⌥, ⌃, ⇧ and fn can be held. Esc cancels." }
                return nil
            }
            let down = HoldKey.down(in: event.cgEvent?.flags ?? [])
            if !down.isEmpty {
                if down.count > pressed.count { pressed = down }
            } else if pressed.count > HoldCombo.limit {
                hint = "Three keys at most. Try again."
                pressed = []
            } else if !pressed.isEmpty {
                key = HoldCombo(keys: pressed)
                stop()
            }
            return event
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

/// Plain actions first, then Applications and Folders as submenus.
struct ActionPicker: View {
    @Binding var action: ActionSpec

    private var choices: [ActionSpec] {
        let all = ActionSpec.palette()
        // The current action stays listed even if its app is not running, so it keeps its tick.
        return all + (all.contains(action) ? [] : [action])
    }

    var body: some View {
        let choices = choices
        Menu {
            ForEach(choices.filter { if case .openApp = $0 { false } else if case .openFolder = $0 { false } else { true } }, id: \.self) { item($0) }
            Divider()
            Menu("Applications") {
                ForEach(choices.filter { if case .openApp = $0 { true } else { false } }.sorted { $0.title < $1.title }, id: \.self) { item($0) }
                Divider()
                Button("Choose app…") {
                    if let url = choosePath(folder: false), let id = Bundle(url: url)?.bundleIdentifier { action = .openApp(id) }
                }
            }
            Menu("Folders") {
                ForEach(choices.filter { if case .openFolder = $0 { true } else { false } }, id: \.self) { item($0) }
                Divider()
                Button("Choose folder…") {
                    if let url = choosePath(folder: true) { action = .openFolder(url.path(percentEncoded: false)) }
                }
            }
        } label: {
            HStack(spacing: 8) {
                if let icon = action.icon(16) { Image(nsImage: icon) } else { Image(systemName: action.symbol) }
                Text(action.title).font(Theme.font(14, .bold)).lineLimit(1)
                SVGIcon(name: "settings-chevron")
            }
            .outlined()
        }
        .menuStyle(.button).buttonStyle(SettingsPressStyle()).menuIndicator(.hidden).fixedSize()
    }

    private func item(_ a: ActionSpec) -> some View {
        Toggle(isOn: Binding(get: { a == action }, set: { _ in action = a })) { ActionLabel(action: a) }
    }
}

/// The system open panel, for one folder or one app. nil if cancelled.
private func choosePath(folder: Bool) -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = folder
    panel.canChooseFiles = !folder
    if !folder {
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
    }
    panel.prompt = "Choose"
    return panel.runModal() == .OK ? panel.url : nil
}

struct GesturesTab: View {
    @Bindable var store: Store
    let controller: Controller
    @State private var name = ""
    @State private var action: ActionSpec = .undo
    @State private var selected: Gesture.ID?

    private func removeSelected() {
        store.config.gestures.removeAll { $0.id == selected }
        selected = nil
    }

    var body: some View {
        SettingsSection(title: "Gestures") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Shapes drawn in the middle of the pad, and what each one does.").font(Theme.font(12)).foregroundStyle(Theme.detail)
                    .padding(.horizontal, 12)
                List(selection: $selected) {
                    ForEach($store.config.gestures) { $g in
                        HStack(spacing: 12) {
                            ShapeThumbnail(points: g.samples.first ?? [])
                            Text(g.name).font(Theme.font(16, .medium))
                            Spacer()
                            ActionPicker(action: $g.action)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .onDeleteCommand { removeSelected() }
                .card()
                if let samples = controller.state.recording {
                    if samples.count < 3 {
                        HStack {
                            Text("Hold the key and draw your shape in the middle of the pad. \(samples.count)/3 done.").font(Theme.font(14))
                            Spacer()
                            Button("Cancel") { stopTeaching() }.buttonStyle(SettingsButton(size: 14))
                        }
                    } else {
                        HStack {
                            TextField("Name", text: $name).field().frame(width: 180)
                            ActionPicker(action: $action)
                            Spacer()
                            Button("Cancel") { stopTeaching() }.buttonStyle(SettingsButton(size: 14))
                            Button("Save") {
                                store.config.gestures.append(Gesture(name: name.isEmpty ? "Shape" : name, action: action, samples: samples))
                                stopTeaching()
                            }
                            .buttonStyle(SettingsButton(kind: .primary, size: 14))
                        }
                    }
                } else {
                    ListBar(canRemove: store.config.gestures.contains { $0.id == selected },
                            add: { controller.state.recording = []; controller.state.message = "Draw it 1/3" },
                            remove: removeSelected) {}
                }
            }
        }
        .padding([.horizontal, .bottom], 24).padding(.top, 8)
    }

    private func stopTeaching() {
        controller.state.recording = nil
        controller.state.message = nil
        name = ""
    }
}

struct SnippetsTab: View {
    @Bindable var store: Store
    @State private var selected: Snippet.ID?
    @State private var editing: Snippet?     // the one in the sheet, saved or new

    private func removeSelected() {
        store.config.snippets.removeAll { $0.id == selected }
        selected = nil
    }

    private func edit(_ id: Snippet.ID?) { editing = store.config.snippets.first { $0.id == id } }

    var body: some View {
        SettingsSection(title: "Snippets") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Text ASAP types for you. Give a shape the snippet under Gestures.").font(Theme.font(12)).foregroundStyle(Theme.detail)
                    .padding(.horizontal, 12)
                List(selection: $selected) {
                    ForEach(store.config.snippets) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title).font(Theme.font(16, .medium))
                            Text(s.text).font(Theme.font(12)).lineLimit(1).foregroundStyle(Theme.dim)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .contextMenu(forSelectionType: Snippet.ID.self) { ids in
                    if let id = ids.first { Button("Edit…") { edit(id) } }
                } primaryAction: { edit($0.first) }
                .onDeleteCommand { removeSelected() }
                .card()
                .overlay { if store.config.snippets.isEmpty { Text("No snippets yet").font(Theme.font(14)).foregroundStyle(Theme.dim) } }
                ListBar(canRemove: store.config.snippets.contains { $0.id == selected },
                        add: { editing = Snippet(title: "", text: "") },
                        remove: removeSelected) {
                    Button("Edit…") { edit(selected) }.disabled(!store.config.snippets.contains { $0.id == selected })
                }
            }
        }
        .padding([.horizontal, .bottom], 24).padding(.top, 8)
        .sheet(item: $editing) { snippet in
            SnippetSheet(snippet: snippet) { new in
                if let i = store.config.snippets.firstIndex(where: { $0.id == new.id }) { store.config.snippets[i] = new }
                else { store.config.snippets.append(new) }
            }
        }
    }
}

struct SnippetSheet: View {
    @State var snippet: Snippet
    let save: (Snippet) -> Void
    @Environment(\.dismiss) private var dismiss

    private var complete: Bool { [snippet.title, snippet.text].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Name").font(Theme.font(14, .medium))
            TextField("Name", text: $snippet.title).field()
            Text("Text to type").font(Theme.font(14, .medium))
            TextField("Text to type", text: $snippet.text, axis: .vertical).lineLimit(4...8).padding(.vertical, 10).field()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(SettingsButton(size: 14)).keyboardShortcut(.cancelAction)
                Button("Save") { save(snippet); dismiss() }.buttonStyle(SettingsButton(kind: .primary, size: 14))
                    .keyboardShortcut(.defaultAction).disabled(!complete)
            }
            .padding(.top, 8)
        }
        .labelsHidden()
        .padding(20)
        .frame(width: 380)
        .foregroundStyle(.white)
        .background(.black)
    }
}

extension View {
    /// The rounded, outlined box every list in Settings sits in.
    func card() -> some View {
        listStyle(.inset)
            .scrollContentBackground(.hidden)
            .padding(4)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line))
    }
}

/// A taught shape drawn small. Points have y up, like the trackpad.
struct ShapeThumbnail: View {
    let points: [CGPoint]

    var body: some View {
        Canvas { context, size in
            let xs = points.map(\.x), ys = points.map(\.y)
            guard let x0 = xs.min(), let x1 = xs.max(), let y0 = ys.min(), let y1 = ys.max() else { return }
            let span = max(x1 - x0, y1 - y0, 0.001), side = min(size.width, size.height) - 6
            var path = Path()
            path.addLines(points.map { CGPoint(x: size.width / 2 + ($0.x - (x0 + x1) / 2) / span * side,
                                               y: size.height / 2 - ($0.y - (y0 + y1) / 2) / span * side) })
            context.stroke(path, with: .color(Theme.blue), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 28, height: 28)
        .background(Theme.line, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityHidden(true)
    }
}

private struct ActionLabel: View {
    let action: ActionSpec

    var body: some View {
        if let icon = action.icon(14) { Label { Text(action.title) } icon: { Image(nsImage: icon) } }
        else { Label(action.title, systemImage: action.symbol) }
    }
}
