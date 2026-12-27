import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = Controller()
    private var item: NSStatusItem!
    private var settings: NSWindow?
    private let services = Services()
    private var lock: NSMenuItem!

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.and.hand.point.up.left.filled", accessibilityDescription: "MacPad")
        if item.button?.image == nil { item.button?.title = "▭" }
        let menu = NSMenu()
        let status = menu.addItem(withTitle: "Starting…", action: nil, keyEquivalent: "")
        let permission = menu.addItem(withTitle: "Grant Permission…", action: #selector(openSystemSettings), keyEquivalent: "")
        controller.onStatus = { [weak controller] in status.title = $0; permission.isHidden = controller?.permitted == true }
        menu.addItem(.separator())
        // The shortcuts shown here are handled globally by the Controller's event tap, not by this menu.
        let draw = menu.addItem(withTitle: "Draw on Screen", action: #selector(toggleDraw), keyEquivalent: "d")
        draw.keyEquivalentModifierMask = [.control, .option]
        controller.onDrawing = { draw.state = $0 ? .on : .off }
        lock = menu.addItem(withTitle: "Lock Pad On", action: #selector(toggleLock), keyEquivalent: "l")
        lock.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        services.addItems(to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit MacPad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.delegate = self
        item.menu = menu
        NSApp.mainMenu = Self.editMenu()
        controller.onRun = { [weak self] action in self?.services.opened(action) }
        controller.start()
        services.start()
    }

    @objc private func toggleDraw() { controller.setDrawing(!controller.drawing) }
    @objc private func toggleLock() { controller.setLocked(!controller.locked) }

    func menuWillOpen(_ menu: NSMenu) { lock.state = controller.locked ? .on : .off }

    @objc private func openSettings() {
        if settings == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "MacPad Settings"
            w.contentView = NSHostingView(rootView: SettingsView(controller: controller, usage: services.usage))
            w.isReleasedWhenClosed = false
            w.center()
            settings = w
        }
        settings?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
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
