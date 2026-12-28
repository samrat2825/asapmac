import SwiftUI

/// The download speed card under the notch, measured by macOS's own `networkQuality`. It stays up until closed.
@Observable final class SpeedTest {
    enum Result: Equatable { case testing, stopped, mbps(Int), failed }

    private(set) var open = false
    private(set) var result = Result.testing
    private(set) var expanded = false
    private(set) var reading = Reading()   // live while testing, the tool's own summary afterwards
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var pinger: Process?
    @ObservationIgnored private var livePing: Int?     // stands in until the tool reports its own, at the very end
    // Always tall enough for the details, so opening them only grows what is drawn.
    @ObservationIgnored private let card = NotchPanel(size: CGSize(width: size.width, height: size.height + more), drop: 16, fitted: true)

    /// Speeds in Mbps, ping in milliseconds, responsiveness in round trips a minute. nil until reported.
    struct Reading: Equatable { var down: Int?, up: Int?, ping: Int?, responsiveness: Int? }

    static let size = CGSize(width: 258, height: 96), more = 29.0   // as in Figma

    func toggle() {
        if open { close(); return }
        open = true
        card.show { SpeedView(model: self) }
        run()
    }

    func close() {
        guard open else { return }
        open = false
        stop()
        card.hide()
        expanded = false
    }

    func toggleDetails() {
        guard open else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(still ? nil : .smooth(duration: 0.26)) { expanded.toggle() }
    }

    func contains(_ p: NSPoint) -> Bool { card.contains(p) }
    func setHidden(_ on: Bool) { guard open else { return }; on ? card.hide() : card.show { SpeedView(model: self) } }

    /// Download and upload together, ten seconds at most. It moves real data (well over 100 MB on a fast line), so it runs only when asked.
    func run() {
        stop()
        result = .testing
        reading = Reading()
        livePing = nil
        // Apple's test server, which networkQuality talks to anyway.
        pinger = Self.tool("/sbin/ping", ["-c", "10", "-i", "1", "mensura.cdn-apple.com"]) { [weak self] p, text, _ in
            guard let self, pinger === p, result == .testing, let ms = Self.ping(from: text) else { return }
            livePing = ms
            reading.ping = ms
        }
        process = Self.tool("/usr/bin/networkQuality", ["-M", "10"]) { [weak self] p, text, finished in
            guard let self, process === p else { return }   // closed or restarted since
            reading = Self.reading(from: text)
            reading.ping = reading.ping ?? livePing
            guard finished else { return }
            pinger?.terminate()
            process = nil
            // Only the summary counts as a result: a run cut off midway has live speeds but no capacity.
            result = text.contains("Downlink capacity") ? reading.down.map(Result.mbps) ?? .failed : .failed
        }
        if process == nil { result = .failed }
    }

    /// Runs a tool on a pseudo-terminal, the only way these print while running, and hands
    /// everything printed so far back on the main thread. nil when it would not start.
    private static func tool(_ path: String, _ arguments: [String], update: @escaping (Process, String, Bool) -> Void) -> Process? {
        var reader: Int32 = 0, writer: Int32 = 0
        guard openpty(&reader, &writer, nil, nil, nil) == 0 else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle(fileDescriptor: writer, closeOnDealloc: false)
        p.standardError = FileHandle.nullDevice
        let started = (try? p.run()) != nil
        Darwin.close(writer)   // the tool has its own copy; ours would keep the read below from ending
        guard started else { Darwin.close(reader); return nil }
        DispatchQueue.global().async {
            var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
            while case let n = read(reader, &buffer, buffer.count), n > 0 {
                data.append(contentsOf: buffer[0..<n])
                let text = String(decoding: data, as: UTF8.self)
                DispatchQueue.main.async { update(p, text, false) }
            }
            Darwin.close(reader)
            p.waitUntilExit()
            let text = String(decoding: data, as: UTF8.self)
            DispatchQueue.main.async { update(p, text, true) }
        }
        return p
    }

    /// The tool can't be paused, so this ends the run and leaves the last speed showing.
    func pause() {
        stop()
        result = .stopped
    }

    private func stop() {
        process?.terminate()
        process = nil
        pinger?.terminate()
        pinger = nil
    }

    /// The quickest round trip ping has printed so far, the closest to an idle line.
    static func ping(from text: String) -> Int? {
        text.matches(of: #/time=([0-9.]+) ms/#).compactMap { Double($0.1) }.min().map { Int($0.rounded()) }
    }

    /// Reads the tool's text: the latest "Downlink: … - Uplink: …" line, replaced by the summary once printed.
    static func reading(from text: String) -> Reading {
        func last(_ pattern: String) -> Int? {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let m = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).last,
                  let number = Range(m.range(at: 1), in: text), var value = Double(text[number]) else { return nil }
            if m.numberOfRanges > 2, let unit = Range(m.range(at: 2), in: text) {
                value *= ["G": 1000, "K": 0.001][String(text[unit])] ?? 1
            }
            return Int(value.rounded())
        }
        let speed = #" ([0-9.]+) ([KMG])bps"#
        return Reading(down: last("Downlink capacity:" + speed) ?? last("Downlink:" + speed),
                       up: last("Uplink capacity:" + speed) ?? last("Uplink:" + speed),
                       ping: last(#"Idle Latency: ([0-9.]+) milli"#),
                       responsiveness: last(#"Responsiveness: [^\n]*?([0-9]+) RPM"#))
    }
}

struct SpeedView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var model: SpeedTest
    private static let dim = Color(white: 0x71 / 255)

    var body: some View {
        let testing = model.result == .testing
        VStack(spacing: 12) {
            VStack(spacing: model.expanded ? 8 : 12) {
                HStack(spacing: 4) {
                    SVGIcon(name: "speed-gauge")
                    Text("Download Speed").font(Theme.font(12)).foregroundStyle(Self.dim)
                    Spacer()
                    button("speed-chevron", model.expanded ? "Fewer details" : "More details", size: 20, flip: CGSize(width: 1, height: model.expanded ? -1 : 1)) { model.toggleDetails() }
                }
                .frame(height: 20)
                HStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        switch model.result {
                        case .testing, .stopped: speed(model.reading.down ?? 0)
                        case .mbps(let n): speed(n)
                        case .failed: Text("Couldn’t test").font(Theme.font(24))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    button(testing ? "speed-pause" : "speed-restart", testing ? "Stop test" : "Test again", size: 48,
                           flip: CGSize(width: testing ? 1 : -1, height: 1)) { testing ? model.pause() : model.run() }
                        .background(Color(white: 0x1C / 255), in: Circle())
                }
                .frame(height: 48)
            }
            if model.expanded {
                HStack(spacing: 12) {
                    detail("speed-ping", "Ping", model.reading.ping, "ms")
                    detail("speed-upload", "Upload", model.reading.up, "Mbps")
                    Spacer(minLength: 0)
                }
                .frame(height: 21)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .foregroundStyle(.white)
        .frame(width: SpeedTest.size.width, height: SpeedTest.size.height + (model.expanded ? SpeedTest.more : 0), alignment: .top)
        .background(.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .frame(height: SpeedTest.size.height + SpeedTest.more, alignment: .top)   // the panel's height
    }

    @ViewBuilder private func speed(_ n: Int) -> some View {
        Text("\(n)").font(Theme.font(58, .bold)).lineLimit(1).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true).counting(n, still: reduceMotion)
        Text("Mbps").font(Theme.font(20, .medium)).foregroundStyle(Self.dim).fixedSize()
    }

    /// Counts up from 0 while testing, like the main number; "–" once a run ends without it.
    private func detail(_ icon: String, _ name: String, _ value: Int?, _ unit: String) -> some View {
        let shown = value ?? (model.result == .testing ? 0 : nil)
        return HStack(spacing: 4) {
            SVGIcon(name: icon)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(shown.map(String.init) ?? "–").font(Theme.font(14)).counting(shown ?? 0, still: reduceMotion)
                Text(unit).font(Theme.font(12)).foregroundStyle(Self.dim)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(value.map { "\($0) \(unit)" } ?? "not measured")")
    }

    private func button(_ icon: String, _ label: String, size: CGFloat, flip: CGSize, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            SVGIcon(name: icon).scaleEffect(x: flip.width, y: flip.height)
                .frame(width: size, height: size).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private extension View {
    /// Rolls the digits to a new number.
    func counting(_ n: Int, still: Bool) -> some View {
        contentTransition(.numericText()).animation(still ? nil : .easeOut(duration: 0.18), value: n)
    }
}
