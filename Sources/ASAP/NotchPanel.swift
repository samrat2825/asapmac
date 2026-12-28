import QuartzCore
import SwiftUI

/// A card floating under the menu bar, so under the notch where there is one. It never takes the keyboard.
final class NotchPanel {
    private var panel: NSPanel?
    private let fitted: Bool      // Figma's size for the screen it is on, not `Layout.zoom`
    private var zoom: CGFloat = 0
    private var size = CGSize.zero
    private let drop: CGFloat     // below the menu bar

    private let design: CGSize    // what the content is laid out at, then zoomed
    private let grows: Bool       // out of the notch, as the timer does
    private let arrival = Arrival()

    init(size: CGSize, drop: CGFloat = 8, fitted: Bool = false, grows: Bool = true) {
        design = size
        self.grows = grows
        self.drop = drop
        self.fitted = fitted
    }

    /// Figma draws a screen 1512 points wide (a 14" MacBook Pro). Held back on big monitors, whose points are larger.
    static func fit(screenWidth: CGFloat) -> CGFloat { min(max(screenWidth / 1512, 0.85), 1.35) }

    var visible: Bool { panel?.isVisible == true }

    func contains(_ p: NSPoint) -> Bool { visible && panel?.frame.contains(p) == true }

    func show<Content: View>(@ViewBuilder _ content: () -> Content) {
        let now = fitted ? NSScreen.main.map { Self.fit(screenWidth: $0.frame.width) } ?? 1 : Layout.zoom
        if now != zoom {   // first time, or now on a screen of another width
            zoom = now
            size = CGSize(width: design.width * zoom, height: design.height * zoom)
            panel?.orderOut(nil)
            panel = nil
        }
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .screenSaver
            p.isOpaque = false
            p.backgroundColor = .clear
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = FirstClickHostingView(rootView: Grow(arrival: arrival, content: content().font(Theme.font(13)).frame(width: design.width, height: design.height))
                .scaleEffect(zoom).frame(width: size.width, height: size.height))
            arrival.done = false
            panel = p
        }
        if let f = NSScreen.main?.visibleFrame { panel?.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.maxY - size.height - drop)) }
        let entering = !visible
        panel?.presentMacPadPanel()
        guard entering else { return }
        if !grows || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { arrival.done = true; return }
        // A turn later, so the closed shape is on screen first.
        DispatchQueue.main.async { [weak self] in
            guard let self, visible else { return }
            withAnimation(.spring(duration: 0.36, bounce: 0.08)) { self.arrival.done = true }
        }
    }

    func hide() { panel?.orderOut(nil); arrival.done = false }
}

@Observable private final class Arrival { var done = false }

private struct Grow<Content: View>: View {
    var arrival: Arrival
    let content: Content
    var body: some View {
        content.scaleEffect(x: arrival.done ? 1 : 0.45, y: arrival.done ? 1 : 0.2, anchor: .top).opacity(arrival.done ? 1 : 0)
    }
}

/// The panel never becomes key, so the first click has to count.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension NSPanel {
    /// Only animate entry. Repositioning, keyboard handoff and hiding stay immediate.
    func presentMacPadPanel() {
        guard !isVisible else { orderFrontRegardless(); return }
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        alphaValue = animate ? 0.72 : 1
        orderFrontRegardless()
        guard animate else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }
}
