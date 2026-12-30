import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let controller = Controller()
    private var item: NSStatusItem!
    private var settings: NSWindow?
    private let services = Services()
    private var lock: NSMenuItem!
    private let onboarding = Onboarding()
    private var welcome: NSWindow?

    func applicationDidFinishLaunching(_ note: Notification) {
        let firstRun = Onboarding.due(hasSettings: FileManager.default.fileExists(atPath: Store.url.path))   // before Store loads
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = Self.menuBarIcon()
        let menu = NSMenu()
        let status = menu.addItem(withTitle: "Starting…", action: nil, keyEquivalent: "")
        let permission = menu.addItem(withTitle: "Grant Permission…", action: #selector(openSystemSettings), keyEquivalent: "")
        controller.onStatus = { [weak self] in
            status.title = $0
            guard let self else { return }
            permission.isHidden = controller.permitted
            let granted = controller.permitted && !onboarding.permitted
            onboarding.permitted = controller.permitted
            if granted { showWindow(welcome) }   // back in front of System Settings
        }
        menu.addItem(.separator())
        // The shortcuts shown here are handled globally by the Controller's event tap, not by this menu.
        let draw = menu.addItem(withTitle: "Draw on Screen", action: #selector(toggleDraw), keyEquivalent: "d")
        draw.keyEquivalentModifierMask = [.control, .option]
        controller.onDrawing = { draw.state = $0 ? .on : .off }
        lock = menu.addItem(withTitle: "Lock Pad On", action: #selector(toggleLock), keyEquivalent: "l")
        lock.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(.separator())
        let settings = menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        // macOS 27 puts a gear on this one item, which indents it past its neighbours. By name, so older SDKs still build.
        if settings.responds(to: Selector(("setPreferredImageVisibility:"))) { settings.setValue(2, forKey: "preferredImageVisibility") }   // .hidden
        menu.addItem(withTitle: "Edit Layout…", action: #selector(editLayout), keyEquivalent: "")
        menu.addItem(withTitle: "Replay Welcome Tour", action: #selector(replayWelcome), keyEquivalent: "")
        services.addItems(to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ASAP", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.delegate = self
        item.menu = menu
        NSApp.mainMenu = Self.editMenu()
        controller.onRun = { [weak self] action in self?.services.opened(action) }
        controller.onTried = { [weak self] in self?.onboarding.tried.insert($0) }
        controller.openSettings = { [weak self] in
            guard let self else { return }
            if controller.locked { controller.setLocked(false) }   // or it would cover Settings
            showSettings(tab: 0)
        }
        controller.start(prompt: !firstRun)
        services.start(ask: !firstRun)
        if firstRun { openWelcome() }
    }

    /// Unlocked first: the pad floats above every window, so it would cover Settings.
    @objc private func editLayout() {
        controller.closeGesture()
        if controller.locked { controller.setLocked(false) }
        showSettings(tab: 1)
    }

    @objc private func replayWelcome() {
        onboarding.step = .welcome
        onboarding.tried = []
        onboarding.picked = nil
        if welcome == nil { openWelcome() } else { showWindow(welcome) }
    }

    private var slot: CGRect?   // the welcome window's pad, from the top left of its content

    private func openWelcome() {
        let size = WelcomeView.size
        let visible = NSScreen.main?.visibleFrame.size ?? size
        let k = min(1, visible.width / size.width, visible.height / size.height)
        let unlock = { [controller] in controller.closeGesture(); if controller.locked { controller.setLocked(false) } }
        let view = WelcomeView(model: onboarding, pad: controller.state, usage: services.usage, spotify: controller.spotifyControl, scale: k, anchor: { [weak self] rect in
            self?.slot = rect
            self?.anchorPad()
        }, openPane: { pane in
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
        }, unlockPad: unlock, close: { [weak self] in
            Onboarding.done()
            self?.welcome?.close()
        })
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: size.width * k, height: size.height * k),
                         styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Welcome to ASAP"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.toolbar = NSToolbar()   // an empty one, which sets the traffic lights in from the corner as the design has them
        w.toolbarStyle = .unified
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = .black
        w.isMovableByWindowBackground = true
        let host = NSHostingView(rootView: view.font(Theme.font(13)).ignoresSafeArea())
        host.sizingOptions = []
        w.contentView = host
        w.setContentSize(NSSize(width: size.width * k, height: size.height * k))
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        welcome = w
        showWindow(w)
    }

    /// Only while the welcome is the window being used: elsewhere the pad comes up where it always does.
    private func anchorPad() {
        guard let welcome, welcome.isKeyWindow, let slot, let content = welcome.contentView else { return controller.anchor(nil) }
        let frame = welcome.convertToScreen(content.convert(content.bounds, to: nil))
        controller.anchor(CGRect(x: frame.minX + slot.minX, y: frame.maxY - slot.maxY, width: slot.width, height: slot.height))
    }

    func windowDidBecomeKey(_ note: Notification) { if note.object as? NSWindow === welcome { anchorPad() } }
    func windowDidResignKey(_ note: Notification) { if note.object as? NSWindow === welcome { controller.anchor(nil) } }
    func windowDidMove(_ note: Notification) { if note.object as? NSWindow === welcome { anchorPad() } }

    private func showWindow(_ window: NSWindow?) {
        guard let window else { return }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Closed early with the permission in place: they know their way, so it does not come back. Without it, it does.
    func windowWillClose(_ note: Notification) {
        guard note.object as? NSWindow === welcome else { return }
        controller.closeGesture()
        if controller.locked { controller.setLocked(false) }   // or it would sit over Settings
        controller.anchor(nil)
        slot = nil
        guard controller.permitted else { return }   // kept, so opening the app again shows it
        Onboarding.done()
        welcome = nil
    }

    /// Opening the app again brings back a welcome that is lost behind other windows.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow(welcome)
        return true
    }

    /// The mascot's head and face, without the legs, as a template image, so it follows the menu bar's colour.
    static func menuBarIcon() -> NSImage {
        let box = MascotArt.head.boundingBox.insetBy(dx: -8, dy: -8)   // with the outline
        let scale = 16 / box.height
        let image = NSImage(size: NSSize(width: box.width * scale, height: 16), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -box.minX, y: -box.minY)
            context.addPath(MascotArt.rim(MascotArt.head, 16)); context.fillPath()
            context.setBlendMode(.clear); context.addPath(MascotArt.head); context.fillPath()
            context.setBlendMode(.normal)
            for part in [MascotArt.eyes(closed: false), MascotArt.mouth] { context.addPath(part); context.fillPath() }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "ASAP"
        return image
    }

    @objc private func toggleDraw() { controller.setDrawing(!controller.drawing) }
    @objc private func toggleLock() { controller.setLocked(!controller.locked) }

    func menuWillOpen(_ menu: NSMenu) { lock.state = controller.locked ? .on : .off }

    @objc private func openSettings() { showSettings(tab: 0) }

    private func showSettings(tab: Int) {
        if settings == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "ASAP Settings"
            // The design's own dark window: no title, the traffic lights on black.
            w.appearance = NSAppearance(named: .darkAqua)
            w.backgroundColor = .black
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.titlebarSeparatorStyle = .none
            w.toolbar = NSToolbar()   // gives the title bar its 52 points
            w.toolbarStyle = .unified
            w.contentView = NSHostingView(rootView: SettingsView(controller: controller, usage: services.usage, feedback: services.feedback).font(Theme.font(13)))
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: 1078, height: 724))
            w.contentMinSize = NSSize(width: 860, height: 520)
            w.center()
            settings = w
        }
        UserDefaults.standard.set(tab, forKey: "settings.tab")
        showWindow(settings)
    }

    /// Never seen (the app has no menu bar of its own), but without it ⌘C, ⌘V and ⌘A do nothing in text fields.
    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let menu = NSMenu()
        let item = NSMenuItem()
        item.submenu = edit
        menu.addItem(item)
        return menu
    }

    @objc private func openSystemSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
