import SwiftUI

/// The download speed card under the notch, measured by macOS's own `networkQuality`. It stays up until closed.
@Observable final class SpeedTest {
    enum Result: Equatable { case testing, stopped, mbps(Int), failed }

    private(set) var open = false
    private(set) var result = Result.testing
    private(set) var expanded = false
    private(set) var reading = Reading()   // live while testing, the tool's own summary afterwards
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var card = SpeedTest.panel(expanded: false)

    /// Speeds in Mbps, ping in milliseconds, responsiveness in round trips a minute. nil until reported.
    struct Reading: Equatable { var down: Int?, up: Int?, ping: Int?, responsiveness: Int? }

    static let size = CGSize(width: 268, height: 107), more = 28.0

    private static func panel(expanded: Bool) -> NotchPanel {
        NotchPanel(size: CGSize(width: size.width, height: size.height + (expanded ? more : 0)), drop: 16, fitted: true)
    }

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
        if expanded { expanded = false; card = Self.panel(expanded: false) }
    }

    func toggleDetails() {
        guard open else { return }
        expanded.toggle()
        card.hide()
        card = Self.panel(expanded: expanded)   // a panel keeps the size it was made with
        card.show { SpeedView(model: self) }
    }

    func contains(_ p: NSPoint) -> Bool { card.contains(p) }
    func setHidden(_ on: Bool) { guard open else { return }; on ? card.hide() : card.show { SpeedView(model: self) } }

    /// Download and upload together, ten seconds at most. It moves real data (well over 100 MB on a fast line), so it runs only when asked.
    func run() {
        stop()
        result = .testing
        reading = Reading()
        process = Self.networkQuality { [weak self] p, text, finished in
            guard let self, process === p else { return }   // closed or restarted since
            reading = Self.reading(from: text)
            guard finished else { return }
            process = nil
            // Only the summary counts as a result: a run cut off midway has live speeds but no capacity.
            result = text.contains("Downlink capacity") ? reading.down.map(Result.mbps) ?? .failed : .failed
        }
        if process == nil { result = .failed }
    }

    /// Runs Apple's tool on a pseudo-terminal, the only way it prints speeds while testing, and hands
    /// everything printed so far back on the main thread. nil when it would not start.
    private static func networkQuality(update: @escaping (Process, String, Bool) -> Void) -> Process? {
        var reader: Int32 = 0, writer: Int32 = 0
        guard openpty(&reader, &writer, nil, nil, nil) == 0 else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        p.arguments = ["-M", "10"]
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
    private static let red = Color(red: 1, green: 0.35, blue: 0.37), orange = Color(red: 1, green: 0.48, blue: 0.28)
    private static let dim = Color.white.opacity(0.58)

    var body: some View {
        let width = SpeedTest.size.width, height = SpeedTest.size.height + (model.expanded ? SpeedTest.more : 0)
        let testing = model.result == .testing
        ZStack(alignment: .topLeading) {
            Image(systemName: "gauge.open.with.lines.needle.67percent.and.arrowtriangle").font(.system(size: 15)).foregroundStyle(Self.red)
                .position(x: 26, y: 20)
            Text("Download Speed").font(.system(size: 13)).foregroundStyle(Self.dim)
                .frame(width: 180, alignment: .leading).position(x: 39 + 90, y: 20)
            button(model.expanded ? "chevron.up" : "chevron.down", model.expanded ? "Fewer details" : "More details", font: 14, size: 24) { model.toggleDetails() }
                .position(x: width - 26, y: 20)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                switch model.result {
                case .testing, .stopped: speed(model.reading.down ?? 0).opacity(0.6)
                case .mbps(let n): speed(n)
                case .failed: Text("Couldn’t test").font(.system(size: 24))
                }
            }
            .frame(width: 180, height: 72, alignment: .leading)
            .position(x: 14 + 90, y: model.expanded ? 63 : 67)
            button(testing ? "pause" : "arrow.clockwise", testing ? "Stop test" : "Test again", font: 20, size: 48) { testing ? model.pause() : model.run() }
                .foregroundStyle(testing ? Self.orange : .white)
                .background(.white.opacity(0.04), in: Circle())
                .position(x: width - 39, y: model.expanded ? 67 : 68)
            if model.expanded {
                HStack(spacing: 18) {
                    detail("hourglass", "Ping", model.reading.ping, "ms")
                    detail("square.and.arrow.up", "Upload", model.reading.up, "Mbps")
                }
                .frame(width: width - 36, alignment: .leading)
                .position(x: width / 2, y: 113)
            }
        }
        .foregroundStyle(.white)
        .frame(width: width, height: height)
        .background(.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder private func speed(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 60, weight: .bold)).lineLimit(1).minimumScaleFactor(0.5)
            .contentTransition(.numericText()).animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: n)
        Text("Mbps").font(.system(size: 23, weight: .semibold)).foregroundStyle(Self.dim).fixedSize()
    }

    private func detail(_ symbol: String, _ name: String, _ value: Int?, _ unit: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 12))
            (Text(value.map(String.init) ?? "–").monospacedDigit() + Text(unit).foregroundColor(Self.dim)).font(.system(size: 14))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(value.map { "\($0) \(unit)" } ?? "not measured")")
    }

    private func button(_ symbol: String, _ label: String, font: CGFloat, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: font, weight: .medium))
                .frame(width: size, height: size).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
