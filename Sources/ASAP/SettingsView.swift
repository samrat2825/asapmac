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
        (0, "General", "settings-general"), (1, "Layout", "settings-layout"), (2, "Gestures", "settings-gestures"),
        (5, "Widgets", "settings-widgets"), (6, "Servers", "settings-servers"),
    ]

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
        case 1: LayoutTab(store: store, controller: controller)
        case 2: GesturesTab(store: store, controller: controller)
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
                item("Report Bugs", "settings-bug", inset: 6) { if let url = Services.form("https://tally.so/r/VpV8xl") { open(url.absoluteString) } }
                item("Help", "settings-help", inset: 6) { open("https://asapmac.com/help") }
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
                    HoldKeyRow(key: $store.config.holdKey, other: store.config.gestureCombo, carded: true) {
                        AnyView(HStack(spacing: 8) {
                            Text("Hold shortcut key to show pad").font(Theme.font(12)).foregroundStyle(Theme.detail)
                            more("Show More", "Show Less", $activationMore)
                        })
                    }
                    if activationMore {
                        note("Hold to show the pad. Double-tap to lock it on, double-tap again to release. A locked pad can be clicked and dragged with the pointer.")
                    }
                    SettingsDivider()
                    ShortcutRow(title: "Settings", detail: "Opens this window.", shortcut: $store.config.settingsShortcut,
                                standard: .settings, other: store.config.snippetShortcut ?? .snippets)
                    SettingsDivider()
                    ShortcutRow(title: "Snippets", detail: "Opens the list of snippets, and closes it again.", shortcut: $store.config.snippetShortcut,
                                standard: .snippets, other: store.config.settingsShortcut ?? .settings)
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
    var standard = HoldCombo.standard
    let other: HoldCombo          // the other hold shortcut, which this one must differ from
    var title = "Shortcuts"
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
                Text(title).font(Theme.font(16, .medium))
                caption()
            }
            Spacer()
            Text(shown).font(Theme.font(14, .bold)).outlined().accessibilityLabel("Hold keys \(shown)")
            if key != standard && !standard.isSame(as: other) {
                Button("Reset") { key = standard; stop() }.buttonStyle(SettingsButton()).help("Back to \(standard.title)")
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
            if key != standard && !standard.isSame(as: other) { Button("Reset") { key = standard; stop() }.help("Back to \(standard.title)") }
        }
        .onDisappear { stop() }
        if monitor != nil { Text(hint).font(Theme.font(10)).foregroundStyle(.secondary) }
    }

    private func record() {
        pressed = []
        hint = Self.prompt
        Controller.recordingShortcut = true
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
            } else if !pressed.isEmpty, HoldCombo(keys: pressed).isSame(as: other) {
                hint = "The other shortcut already uses that. Try again."
                pressed = []
            } else if !pressed.isEmpty {
                key = HoldCombo(keys: pressed)
                stop()
            }
            return event
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor); Controller.recordingShortcut = false }
        monitor = nil
    }
}

/// A key shortcut; "Change" takes the next key pressed with ⌘, ⌥ or ⌃.
struct ShortcutRow: View {
    let title: String
    let detail: String
    @Binding var shortcut: Shortcut?
    let standard: Shortcut
    let other: Shortcut
    @State private var monitor: Any?
    @State private var hint = ShortcutRow.prompt
    private static let prompt = "Press a key together with ⌃ or ⌥. Esc cancels."

    var body: some View {
        SettingsRow(title: title, detail: monitor == nil ? detail : hint) {
            Text(monitor == nil ? (shortcut ?? standard).title : "Waiting…").font(Theme.font(14, .bold)).outlined()
            if shortcut != nil && !standard.clashes(with: other) { Button("Reset") { shortcut = nil; stop() }.buttonStyle(SettingsButton()).help("Back to \(standard.title)") }
            Button(monitor == nil ? "Change" : "Cancel") { monitor == nil ? record() : stop() }.buttonStyle(SettingsButton(kind: .filled))
        }
        .onDisappear { stop() }
    }

    private func record() {
        hint = Self.prompt
        Controller.recordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stop(); return nil }
            let new = Shortcut(key: Int64(event.keyCode), flags: event.cgEvent?.flags ?? [], character: event.charactersIgnoringModifiers ?? "")
            if let new, new.clashes(with: other) {
                hint = "The other shortcut already uses that."
            } else if let new {
                shortcut = new
                stop()
            } else {
                hint = "That one can't be used. Add ⌃ or ⌥, and not ⌃⌥D or ⌃⌥L."
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor); Controller.recordingShortcut = false }
        monitor = nil
    }
}

/// Plain actions first, then Applications and Folders as submenus.
struct ActionPicker: View {
    @Binding var action: ActionSpec
    var singleSnippets = true   // shapes open apps and features, the Snippets list among them, not one snippet each

    private var choices: [ActionSpec] {
        let all = ActionSpec.palette().filter { if case .snippet = $0 { singleSnippets } else { true } }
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

struct LayoutTab: View {
    @Bindable var store: Store
    let controller: Controller
    @State private var dragging: ActionSpec?
    @State private var widgets = Layout.widgets

    private var availableBuiltIn: [ActionSpec] {
        Layout.fullShelfOrder(order: store.config.shelfOrder, widgets: widgets).filter { $0 != .chat || Assistant.available }
    }

    private var hiddenSet: Set<ActionSpec> { Set(store.config.hiddenShelf ?? []) }
    private var visibleShelf: [ActionSpec] { availableBuiltIn.filter { !hiddenSet.contains($0) } }
    private var hiddenShelf: [ActionSpec] { availableBuiltIn.filter { hiddenSet.contains($0) } }

    private var rowButtons: [ActionSpec] {
        let saved = store.config.buttonRow ?? Layout.defaultRow
        return saved.isEmpty ? Layout.defaultRow : saved
    }

    var body: some View {
        SettingsPage {
            SettingsSection(title: "Shelf") {
                SettingsCard {
                    HStack {
                        Text("Pin your most-used tools to the first 5 slots so they show without scrolling.")
                            .font(Theme.font(12)).foregroundStyle(Theme.detail)
                        Spacer()
                        Button("Reset") {
                            store.config.shelfOrder = nil
                            store.config.hiddenShelf = nil
                            controller.layoutChanged()
                        }
                        .buttonStyle(SettingsButton())
                        .disabled(store.config.shelfOrder == nil && (store.config.hiddenShelf ?? []).isEmpty)
                    }
                    let shown = visibleShelf
                    ForEach(Array(shown.enumerated()), id: \.element) { index, item in
                        SettingsDivider()
                        HStack(spacing: 12) {
                            SVGIcon(name: "settings-grip").opacity(0.45).help("Drag to reorder")
                            shelfIcon(item)
                            Text(item.title).font(Theme.font(16, .medium))
                            Spacer()
                            Button("Hide") { setHidden(item, true) }
                                .buttonStyle(SettingsButton(size: 14))
                                .disabled(shown.count <= 1)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                        // Dragging is all there is on screen; VoiceOver still moves a row without it.
                        .accessibilityElement(children: .contain)
                        .accessibilityAction(named: "Move up") { move(item, by: -1) }
                        .accessibilityAction(named: "Move down") { move(item, by: 1) }
                        .opacity(dragging == item ? 0.45 : 1)
                        .onDrag {
                            dragging = item
                            return NSItemProvider(object: item.title as NSString)
                        }
                        .onDrop(of: [.text], delegate: ReorderDrop(
                            target: item,
                            dragging: $dragging,
                            reorder: { from, to in reorder(from: from, to: to) },
                            finish: { controller.layoutChanged() }
                        ))
                        if index == 4 && shown.count > 5 {
                            HStack(spacing: 8) {
                                Theme.outline.frame(height: 1)
                                Text("First 5 visible without scrolling").font(Theme.font(12)).foregroundStyle(Theme.dim).fixedSize()
                                Theme.outline.frame(height: 1)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            if !hiddenShelf.isEmpty {
                SettingsSection(title: "Hidden") {
                    SettingsCard {
                        ForEach(Array(hiddenShelf.enumerated()), id: \.element) { index, item in
                            if index > 0 { SettingsDivider() }
                            HStack(spacing: 12) {
                                shelfIcon(item).opacity(0.6)
                                Text(item.title).font(Theme.font(16, .medium)).foregroundStyle(Theme.dim)
                                Spacer()
                                Button("Show") { setHidden(item, false) }
                                    .buttonStyle(SettingsButton(kind: .filled, size: 14))
                            }
                        }
                    }
                }
            }
            SettingsSection(title: "Button Row") {
                SettingsCard {
                    HStack {
                        Text("The 4 buttons inside the pad, from left to right.")
                            .font(Theme.font(12)).foregroundStyle(Theme.detail)
                        Spacer()
                        Button("Reset") {
                            store.config.buttonRow = nil
                            controller.layoutChanged()
                        }
                        .buttonStyle(SettingsButton())
                        .disabled(store.config.buttonRow == nil)
                    }
                    let buttons = rowButtons
                    ForEach(buttons.indices, id: \.self) { index in
                        SettingsDivider()
                        SettingsRow(title: "Slot \(index + 1)") {
                            ActionPicker(action: Binding(
                                get: { rowButtons[index] },
                                set: { next in
                                    var updated = rowButtons
                                    // One tile per action (tiles are told apart by it): a repeat swaps the two slots.
                                    if let other = updated.firstIndex(of: next) { updated[other] = updated[index] }
                                    updated[index] = next
                                    store.config.buttonRow = updated
                                    controller.layoutChanged()
                                }
                            ))
                        }
                    }
                }
            }
        }
        // A row let go between rows or outside the list still ends the drag, or it stays dimmed.
        .onDrop(of: [.text], isTargeted: nil) { _ in dragging = nil; return true }
        // The pad reads the folder only as it comes up.
        .onAppear { widgets = Widgets.list().map { .widget($0) }; Layout.widgets = widgets; controller.layoutChanged() }
    }

    /// What the pad's shelf shows for it: its icon file, else the same system symbol.
    private func shelfIcon(_ item: ActionSpec) -> some View {
        Group {
            if let icon = item.icon(16) { Image(nsImage: icon) } else { Image(systemName: item.symbol).font(.system(size: 13)) }
        }
        .frame(width: 16, height: 16)
    }

    private func move(_ item: ActionSpec, by delta: Int) {
        var full = Layout.fullShelfOrder(order: store.config.shelfOrder)
        let shown = visibleShelf
        guard let visibleIndex = shown.firstIndex(of: item) else { return }
        let targetIndex = visibleIndex + delta
        guard shown.indices.contains(targetIndex) else { return }
        let other = shown[targetIndex]
        guard let i = full.firstIndex(of: item), let j = full.firstIndex(of: other) else { return }
        full.swapAt(i, j)
        store.config.shelfOrder = full
        controller.layoutChanged()
    }

    private func reorder(from: ActionSpec, to: ActionSpec) {
        guard from != to else { return }
        var full = Layout.fullShelfOrder(order: store.config.shelfOrder)
        guard let i = full.firstIndex(of: from), let j = full.firstIndex(of: to) else { return }
        withAnimation(.smooth(duration: 0.18)) {
            let moved = full.remove(at: i)
            full.insert(moved, at: j)
            store.config.shelfOrder = full
        }
        controller.layoutChanged()
    }

    private func setHidden(_ item: ActionSpec, _ hide: Bool) {
        var hidden = store.config.hiddenShelf ?? []
        if hide {
            if !hidden.contains(item) { hidden.append(item) }
        } else {
            hidden.removeAll { $0 == item }
        }
        store.config.hiddenShelf = hidden.isEmpty ? nil : hidden
        controller.layoutChanged()
    }
}

private struct ReorderDrop<ID: Equatable>: DropDelegate {
    let target: ID
    @Binding var dragging: ID?
    let reorder: (ID, ID) -> Void
    let finish: () -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target else { return }
        reorder(dragging, target)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        finish()
        return true
    }
}

struct GesturesTab: View {
    @Bindable var store: Store
    let controller: Controller
    @State private var name = ""
    @State private var action: ActionSpec = .screenDraw
    @State private var selected: Gesture.ID?

    private func removeSelected() {
        store.config.gestures.removeAll { $0.id == selected }
        selected = nil
    }

    private func hasStarter(_ starter: Gesture) -> Bool {
        store.config.gestures.contains { $0.name == starter.name && $0.samples == starter.samples && $0.swipe == starter.swipe }
    }

    var body: some View {
        SettingsPage {
            SettingsSection(title: "Activation") {
                SettingsCard {
                    HoldKeyRow(key: Binding(get: { store.config.gestureCombo }, set: { store.config.gestureKey = $0 }),
                               standard: .gestureStandard, other: store.config.holdKey, title: "Gesture Trackpad", carded: true) {
                        AnyView(Text("Press to open the gesture trackpad. Esc closes it.").font(Theme.font(12)).foregroundStyle(Theme.detail))
                    }
                }
            }
            SettingsSection(title: "Gestures") {
                SettingsCard {
                    HStack {
                        Text("Shapes and two-finger swipes on the gesture trackpad, and what each one does. Start a shape at the white dot.")
                            .font(Theme.font(12)).foregroundStyle(Theme.detail)
                        Spacer()
                        if controller.state.recording == nil {
                            Button("Add Gesture") {
                                controller.state.recording = []
                                controller.state.message = "Draw it 1/3"
                            }
                            .buttonStyle(SettingsButton(kind: .filled, size: 14))
                        }
                    }
                    if let samples = controller.state.recording {
                        SettingsDivider()
                        if samples.count < 3 {
                            HStack {
                                Text("Press \(store.config.gestureCombo.title) and draw your shape. \(samples.count)/3 done.").font(Theme.font(14))
                                Spacer()
                                Button("Cancel") { stopTeaching() }.buttonStyle(SettingsButton(size: 14))
                            }
                        } else {
                            HStack {
                                TextField("Name", text: $name).field().frame(width: 180)
                                ActionPicker(action: $action, singleSnippets: false)
                                Spacer()
                                Button("Cancel") { stopTeaching() }.buttonStyle(SettingsButton(size: 14))
                                Button("Save") {
                                    store.config.gestures.append(Gesture(name: name.isEmpty ? "Shape" : name, action: action, samples: samples))
                                    stopTeaching()
                                }
                                .buttonStyle(SettingsButton(kind: .primary, size: 14))
                            }
                        }
                    }
                    if store.config.gestures.isEmpty {
                        SettingsDivider()
                        Text("No gestures yet. Draw your own or add a starter shape below.")
                            .font(Theme.font(14)).foregroundStyle(Theme.dim)
                            .padding(.vertical, 4)
                    } else {
                        ForEach($store.config.gestures) { $g in
                            SettingsDivider()
                            HStack(spacing: 12) {
                                ShapeThumbnail(points: g.samples.first ?? [], swipe: g.swipe)
                                Text(g.name).font(Theme.font(16, .medium))
                                Spacer()
                                ActionPicker(action: $g.action, singleSnippets: false)
                                Button("Remove", role: .destructive) {
                                    let id = g.id
                                    store.config.gestures.removeAll { $0.id == id }
                                    if selected == id { selected = nil }
                                }
                                .buttonStyle(SettingsButton(size: 14))
                            }
                        }
                    }
                }
            }
            SettingsSection(title: "Starter Shapes") {
                SettingsCard {
                    Text("Added by default. If you remove one, add it back here.")
                        .font(Theme.font(12)).foregroundStyle(Theme.detail)
                    ForEach(Gesture.starters()) { starter in
                        SettingsDivider()
                        HStack(spacing: 12) {
                            ShapeThumbnail(points: starter.samples.first ?? [], swipe: starter.swipe)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(starter.name).font(Theme.font(16, .medium))
                                Text(starter.action.title).font(Theme.font(12)).foregroundStyle(Theme.dim)
                            }
                            Spacer()
                            if hasStarter(starter) {
                                Text("Added").font(Theme.font(14)).foregroundStyle(Theme.dim).padding(.horizontal, 12)
                            } else {
                                Button("Add") {
                                    store.config.gestures.append(Gesture(name: starter.name, action: starter.action, samples: starter.samples, swipe: starter.swipe))
                                }
                                .buttonStyle(SettingsButton(kind: .filled, size: 14))
                            }
                        }
                    }
                }
            }
        }
    }

    private func stopTeaching() {
        controller.state.recording = nil
        controller.state.message = nil
        name = ""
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
    var swipe: SwipeWay?

    var body: some View {
        Canvas { context, size in
            let xs = points.map(\.x), ys = points.map(\.y)
            guard let x0 = xs.min(), let x1 = xs.max(), let y0 = ys.min(), let y1 = ys.max() else { return }
            let span = max(x1 - x0, y1 - y0, 0.001), side = min(size.width, size.height) - 8
            let mapped = points.map { CGPoint(x: size.width / 2 + ($0.x - (x0 + x1) / 2) / span * side,
                                              y: size.height / 2 - ($0.y - (y0 + y1) / 2) / span * side) }
            var path = Path()
            path.addLines(mapped)
            context.stroke(path, with: .color(Theme.blue), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if let start = mapped.first {
                let dot = CGRect(x: start.x - 2.2, y: start.y - 2.2, width: 4.4, height: 4.4)
                context.fill(Path(ellipseIn: dot), with: .color(.white))
            }
        }
        .frame(width: 28, height: 28)
        .overlay { if let swipe { Image(systemName: "arrow.\(swipe.rawValue)").foregroundStyle(Theme.blue) } }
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
