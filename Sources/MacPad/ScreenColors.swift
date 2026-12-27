import SwiftUI
import AppKit
import ScreenCaptureKit

struct SampledRGB: Equatable {
    let red: Int, green: Int, blue: Int

    init?(_ color: NSColor) {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ channel: CGFloat) -> Int {
            Int((min(1, max(0, channel)) * 255).rounded())
        }
        red = byte(rgb.redComponent)
        green = byte(rgb.greenComponent)
        blue = byte(rgb.blueComponent)
    }

    var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
    var css: String { "rgb(\(red), \(green), \(blue))" }
    var swatch: Color {
        Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }
}

@Observable final class ScreenColors {
    private(set) var picking = false
    private(set) var last: SampledRGB?
    @ObservationIgnored private var loupe: ColorLoupe?
    @ObservationIgnored private var sampler: NSColorSampler?
    @ObservationIgnored private var toast: NotchPanel?
    @ObservationIgnored private var dismiss: DispatchWorkItem?

    func pick(completion: @escaping () -> Void) {
        picking = true
        dismiss?.cancel()
        toast?.hide()
        let finish: (NSColor?) -> Void = { [weak self] color in
            guard let self else { return }
            self.loupe = nil
            self.sampler = nil
            self.picking = false
            completion()
            guard let color, let sample = SampledRGB(color) else { return }
            self.last = sample
            self.copy(sample.hex)
        }
        Task { @MainActor in
            // Let the pad leave the screen before sampling.
            try? await Task.sleep(nanoseconds: 90_000_000)
            if CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess(),
               let preview = await ColorLoupe.make(finish: finish) {
                self.loupe = preview
                preview.show()
            } else {
                let tool = NSColorSampler()
                self.sampler = tool
                tool.show { finish($0) }
            }
        }
    }

    func copy(_ value: String) {
        let board = NSPasteboard.general
        board.clearContents()
        let copied = board.setString(value, forType: .string)
        dismiss?.cancel()
        // NotchPanel caches its root view, so use a fresh panel for each result.
        toast?.hide()
        toast = NotchPanel(size: CGSize(width: 254, height: 56), fitted: true)
        toast?.show {
            HStack(spacing: 10) {
                if let sample = self.last {
                    Circle().fill(sample.swatch).frame(width: 28, height: 28)
                        .overlay(Circle().strokeBorder(.white.opacity(0.45)))
                }
                Text(value).font(.system(.body, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7)
                Text(copied ? "Copied" : "Copy failed").font(.caption).foregroundStyle(.white.opacity(0.75))
            }
            .foregroundStyle(.white).frame(width: 254, height: 56)
            .background(.black, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        let work = DispatchWorkItem { [weak self] in self?.toast?.hide() }
        dismiss = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
}

struct ColorWidgetRow: View {
    let controller: Controller

    var body: some View {
        let colors = controller.colors
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Color Picker", systemImage: "eyedropper").font(.headline)
                Spacer()
                Button("Pick Color…") { controller.sampleColor() }.disabled(colors.picking)
            }
            if let sample = colors.last {
                HStack {
                    RoundedRectangle(cornerRadius: 6).fill(sample.swatch).frame(width: 28, height: 28)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                    Button(sample.hex) { colors.copy(sample.hex) }.help("Copy HEX")
                    Button(sample.css) { colors.copy(sample.css) }.help("Copy RGB")
                }
            } else {
                Text("Click a pixel to copy its sRGB HEX code. Press Esc to cancel.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}


/// Sample a single frozen frame per display. The floating preview and the cursor
/// are never in that image. Frames are released on selection or cancellation.
private final class ColorLoupe {
    private var windows: [LoupeWindow] = []
    private var finish: ((NSColor?) -> Void)?
    private var monitor: Any?
    private var timer: Timer?
    private let preview = LoupeState()
    private let card = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 270, height: 84),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

    @MainActor static func make(finish: @escaping (NSColor?) -> Void) async -> ColorLoupe? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) else { return nil }
        let picker = ColorLoupe()
        picker.finish = finish
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let display = content.displays.first(where: { $0.displayID == id.uint32Value }) else { return nil }
            let config = SCStreamConfiguration()
            config.showsCursor = false
            config.width = Int(screen.frame.width * screen.backingScaleFactor)
            config.height = Int(screen.frame.height * screen.backingScaleFactor)
            config.colorSpaceName = CGColorSpace.sRGB
            let filter = SCContentFilter(display: display, excludingWindows: [])
            guard let frame = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) else { return nil }
            let window = LoupeWindow(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: false)
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.hidesOnDeactivate = false
            window.frameImage = frame
            let view = LoupeSurface(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.wantsLayer = true
            view.layer?.contents = frame
            window.contentView = view
            window.setFrame(screen.frame, display: false)
            picker.windows.append(window)
        }
        return picker.windows.isEmpty ? nil : picker
    }

    func show() {
        card.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        card.isOpaque = false
        card.backgroundColor = .clear
        card.hasShadow = true
        card.ignoresMouseEvents = true
        card.hidesOnDeactivate = false
        card.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        card.contentView = NSHostingView(rootView: LoupeCard(state: preview))
        windows.forEach { $0.orderFrontRegardless() }
        windows.first?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .leftMouseDown { self.end(self.update()); return nil }
            if event.type == .rightMouseDown || (event.type == .keyDown && event.keyCode == 53) { self.end(nil); return nil }
            return event
        }
        _ = update()
        card.orderFrontRegardless()
        DispatchQueue.main.async { [weak self] in self?.preview.visible = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 90) { [weak self] in self?.end(nil) }
        let clock = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in _ = self?.update() }
        timer = clock
        RunLoop.main.add(clock, forMode: .common)
    }

    private var previous: NSPoint?
    private var color: NSColor?
    private func update() -> NSColor? {
        let point = NSEvent.mouseLocation
        if previous == point { return color }
        guard let window = windows.first(where: { $0.frame.contains(point) }),
              let image = window.frameImage else { return nil }
        previous = point
        let frame = window.frame
        let x = min(image.width - 1, Int((point.x - frame.minX) * CGFloat(image.width) / frame.width))
        let y = max(0, image.height - 1 - Int((point.y - frame.minY) * CGFloat(image.height) / frame.height))
        let rect = CGRect(x: x - 4, y: y - 4, width: 9, height: 9)
        let crop = rect.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let pixels = image.cropping(to: crop),
              let selected = NSBitmapImageRep(cgImage: pixels).colorAt(x: x - Int(crop.minX), y: y - Int(crop.minY)),
              let rgb = SampledRGB(selected) else { return nil }
        color = selected
        preview.sample = rgb
        preview.pixels = pixels
        preview.offset = CGSize(width: crop.minX - rect.minX, height: crop.minY - rect.minY)
        let originX = point.x + 300 < frame.maxX ? point.x + 22 : point.x - 292
        let originY = point.y - 110 > frame.minY ? point.y - 104 : point.y + 20
        card.setFrameOrigin(NSPoint(x: originX, y: originY))
        return selected
    }

    private func end(_ selection: NSColor?) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        timer?.invalidate()
        card.orderOut(nil)
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        let done = finish
        finish = nil
        done?(selection)
    }
}

private final class LoupeWindow: NSPanel {
    var frameImage: CGImage?
    override var canBecomeKey: Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class LoupeSurface: NSView {
    override func resetCursorRects() {
        super.resetCursorRects()
        let cursor: NSCursor
        if let icon = NSImage(systemSymbolName: "eyedropper", accessibilityDescription: "Pick color") {
            let symbol = icon.withSymbolConfiguration(.init(pointSize: 23, weight: .bold)) ?? icon
            cursor = NSCursor(image: symbol, hotSpot: NSPoint(x: 2, y: symbol.size.height - 2))
        } else { cursor = .crosshair }
        addCursorRect(bounds, cursor: cursor)
    }
}

@Observable private final class LoupeState {
    var sample: SampledRGB?
    var pixels: CGImage?
    var offset = CGSize.zero
    var visible = false
}

private struct LoupeCard: View {
    let state: LoupeState
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Color.black
                if let pixels = state.pixels {
                    Image(decorative: pixels, scale: 1).resizable().interpolation(.none)
                        .frame(width: CGFloat(pixels.width) * 7, height: CGFloat(pixels.height) * 7)
                        .offset(x: (state.offset.width + CGFloat(pixels.width) / 2 - 4.5) * 7,
                                y: (state.offset.height + CGFloat(pixels.height) / 2 - 4.5) * 7)
                }
                Canvas { ctx, _ in
                    for i in 1..<9 {
                        let d = CGFloat(i) * 7
                        var line = Path()
                        line.move(to: CGPoint(x: d, y: 0))
                        line.addLine(to: CGPoint(x: d, y: 63))
                        line.move(to: CGPoint(x: 0, y: d))
                        line.addLine(to: CGPoint(x: 63, y: d))
                        ctx.stroke(line, with: .color(.black.opacity(0.16)), lineWidth: 0.5)
                    }
                }
                RoundedRectangle(cornerRadius: 3).stroke(.white, lineWidth: 2)
                    .frame(width: 10, height: 10).shadow(color: .black, radius: 1)
            }
            .frame(width: 63, height: 63).clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    RoundedRectangle(cornerRadius: 5).fill(state.sample?.swatch ?? .clear)
                        .frame(width: 20, height: 20).overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.18)))
                    Text(state.sample?.hex ?? "—").font(.system(size: 15, design: .monospaced))
                }
                HStack {
                    Label("Click to copy", systemImage: "doc.on.doc")
                    Spacer()
                    Text("esc").font(.caption).padding(4)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.2)))
                }
            }
        }
        .padding(.horizontal, 12).frame(width: 270, height: 84)
        .foregroundStyle(.white)
        .background(Color(white: 0.16), in: RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.14)))
        .scaleEffect(state.visible || reduced ? 1 : 0.96)
        .opacity(state.visible ? 1 : 0)
        .animation(reduced ? nil : .easeOut(duration: 0.14), value: state.visible)
    }
}
