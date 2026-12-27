import SwiftUI
import AppKit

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
    @ObservationIgnored private var sampler: NSColorSampler?
    @ObservationIgnored private var toast: NotchPanel?
    @ObservationIgnored private var dismiss: DispatchWorkItem?

    func pick(completion: @escaping () -> Void) {
        picking = true
        dismiss?.cancel()
        toast?.hide()
        let tool = NSColorSampler()
        sampler = tool
        DispatchQueue.main.async {
            tool.show { [weak self] color in
                guard let self else { return }
                self.sampler = nil
                self.picking = false
                completion()
                // Escape keeps the previous sample and clipboard intact.
                guard let color, let sample = SampledRGB(color) else { return }
                self.last = sample
                self.copy(sample.hex)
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
