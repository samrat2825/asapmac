import SwiftUI

/// The user's own widgets, shown on a card under the notch: made in Settings (`WebWidget`), or executable files
/// in one folder, each printing JSON.
/// They run as the user, started by an app with the Accessibility permission, so MacPad only runs what was put there by hand.
enum Widgets {
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "MacPad/Widgets")

    /// File names of the widgets: executable scripts, and the ones made in Settings (`WebWidget`).
    static func list(in folder: URL = folder) -> [String] {
        let files = FileManager.default
        return ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).filter { name in
            var isFolder: ObjCBool = false
            let path = folder.appending(path: name).path
            return !name.hasPrefix(".") && files.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue && (files.isExecutableFile(atPath: path) || name.hasSuffix("." + WebWidget.fileExtension))
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    struct Reading: Equatable {
        var title: String?
        var value: String?
        var detail: String?
        var points: [Double]
    }

    /// `{"title": "…", "value": "…", "detail": "…", "points": [1, 2, 3]}`, all optional, but with a value or points.
    static func parse(_ data: Data) -> Reading? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func text(_ key: String) -> String? { (json[key] as? String) ?? (json[key] as? NSNumber)?.stringValue }
        let points = ((json["points"] as? [Any]) ?? []).compactMap { ($0 as? NSNumber)?.doubleValue }.suffix(500)
        let value = text("value") ?? points.last.map { $0.formatted(.number.precision(.fractionLength(0...2))) }
        return value == nil ? nil : Reading(title: text("title"), value: value, detail: text("detail"), points: Array(points))
    }

    enum Output: Equatable { case ok(Data), failed(String) }

    /// Runs a widget off the main thread, with a time limit and an output limit. nil when it would not start.
    static func run(_ file: URL, timeout: TimeInterval = 20, limit: Int = 65_536, done: @escaping (Process, Output) -> Void) -> Process? {
        let p = Process(), pipe = Pipe()
        p.executableURL = file
        // An app started from Finder has next to no PATH: add where Homebrew and the installers put tools such as `aws`.
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:\(home)/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        p.environment = env
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        DispatchQueue.global().async {
            let result = collect(p, pipe.fileHandleForReading, timeout: timeout, limit: limit)
            DispatchQueue.main.async { done(p, result) }
        }
        return p
    }

    /// Waits with `poll`, so a child of the script that keeps the pipe open cannot hang the card past the time limit.
    private static func collect(_ p: Process, _ handle: FileHandle, timeout: TimeInterval, limit: Int) -> Output {
        let end = Date().addingTimeInterval(timeout)
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            var wait = pollfd(fd: handle.fileDescriptor, events: Int16(POLLIN), revents: 0)
            let left = end.timeIntervalSinceNow
            guard left > 0, poll(&wait, 1, Int32(left * 1000)) > 0 else { stop(p); return .failed("Took too long") }
            let n = read(handle.fileDescriptor, &buffer, buffer.count)
            if n <= 0 { break }
            data.append(contentsOf: buffer[0..<n])
            if data.count > limit { stop(p); return .failed("Printed too much") }
        }
        while p.isRunning && end.timeIntervalSinceNow > 0 { usleep(10_000) }
        if p.isRunning { stop(p); return .failed("Took too long") }
        return p.terminationStatus == 0 ? .ok(data) : .failed("Exited with code \(p.terminationStatus)")
    }

    /// The script and whatever it started.
    static func stop(_ p: Process) {
        kill(-p.processIdentifier, SIGKILL)   // its process group: what it left running, even after it has exited
        if p.isRunning { kill(p.processIdentifier, SIGKILL) }
    }
}

/// The card of the widget that is open. It runs the script when opened and when asked again, never on its own.
@Observable final class WidgetCard {
    enum State: Equatable { case loading, loaded(Widgets.Reading), failed(String) }

    private(set) var file: String?     // nil while closed
    private(set) var state = State.loading
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var task: URLSessionDataTask?
    @ObservationIgnored private var run = 0                 // drops the answer of a run since closed or restarted
    @ObservationIgnored private lazy var card = NotchPanel(size: WidgetView.size, drop: 16, fitted: true)
    @ObservationIgnored var onClose: () -> Void = {}

    var open: Bool { file != nil }
    var name: String { ((file ?? "") as NSString).deletingPathExtension }

    /// The tile of the open widget closes it; another widget's tile takes the card over.
    func toggle(_ file: String) {
        if self.file == file { close(); return }
        self.file = file
        card.show { WidgetView(model: self) }
        refresh()
    }

    func refresh() {
        guard let file else { return }
        stop()
        state = .loading
        if file.hasSuffix("." + WebWidget.fileExtension) { return ask(Widgets.folder.appending(path: file)) }
        process = Widgets.run(Widgets.folder.appending(path: file)) { [weak self] p, output in
            guard let self, process === p else { return }   // closed or run again since
            process = nil
            switch output {
            case .failed(let why): state = .failed(why)
            case .ok(let data): state = Widgets.parse(data).map(State.loaded) ?? .failed("No value or points in its output")
            }
        }
        if process == nil { state = .failed("Couldn’t start. Does it begin with #! ?") }
    }

    private func ask(_ file: URL) {
        guard let widget = WebWidget.load(file) else { state = .failed("This widget’s file can’t be read."); return }
        let mine = run
        DispatchQueue.global(qos: .userInitiated).async {
            let request = widget.request()
            DispatchQueue.main.async { [weak self] in
                guard let self, mine == run else { return }
                guard let request else { state = .failed("Open Settings › Widgets and set it up again."); return }
                task = request.fetch { [weak self] result in
                    guard let self, mine == run else { return }
                    switch result {
                    case .failure(let why): state = .failed(why.message)
                    case .success(let json): state = widget.reading(from: json).map(State.loaded) ?? .failed("The number is no longer in the answer. Edit the widget.")
                    }
                }
            }
        }
    }

    func close() {
        guard open else { return }
        file = nil
        stop()
        card.hide()
    }

    func contains(_ p: NSPoint) -> Bool { card.contains(p) }
    func setHidden(_ on: Bool) { guard open else { return }; on ? card.hide() : card.show { WidgetView(model: self) } }
    func dismiss() { close(); onClose() }

    private func stop() {
        if let process { Widgets.stop(process) }
        process = nil
        run += 1
        task?.cancel()
        task = nil
    }
}

struct WidgetView: View {
    var model: WidgetCard
    static let size = MirrorView.size

    private var reading: Widgets.Reading? { if case .loaded(let r) = model.state { r } else { nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text(reading?.title ?? model.name).foregroundStyle(Color(white: 0.6)).lineLimit(1)
                Spacer()
                button("arrow.clockwise", "Run again") { model.refresh() }.disabled(model.state == .loading)
                button("xmark", "Close widget") { model.dismiss() }
            }
            .font(.system(size: 12))
            switch model.state {
            case .loading:
                Text("Running…").foregroundStyle(.gray).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let why):
                Text(why).foregroundStyle(.gray).multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded(let r):
                Text(r.value ?? "").font(.system(size: 34, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
                if r.points.count > 1 {
                    ScaledSparkline(points: r.points)
                }
                if let detail = r.detail { Text(detail).font(.system(size: 12)).foregroundStyle(.gray).lineLimit(2) }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .foregroundStyle(.white)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The line with its highest, middle and lowest values down the right, each on its own rule.
struct ScaledSparkline: View {
    var points: [Double]

    var body: some View {
        let low = points.min() ?? 0, high = points.max() ?? 0
        HStack(spacing: 6) {
            ZStack {
                VStack(spacing: 0) { rule; Spacer(); rule.opacity(high > low ? 1 : 0); Spacer(); rule }
                Sparkline(points: points).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            .padding(.vertical, 6)   // half a label, so each sits level with its rule
            VStack(alignment: .trailing, spacing: 0) {
                label(high).opacity(high > low ? 1 : 0); Spacer(); label((low + high) / 2); Spacer(); label(low).opacity(high > low ? 1 : 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Line chart from \((points.first ?? 0).formatted()) to \((points.last ?? 0).formatted()), lowest \(low.formatted()), highest \(high.formatted())")
    }

    private var rule: some View { Color.gray.opacity(0.25).frame(height: 1) }
    private func label(_ v: Double) -> some View {
        Text(v.formatted(.number.precision(.fractionLength(0...2)))).font(.system(size: 10)).monospacedDigit().foregroundStyle(.gray).frame(height: 12)
    }
}

/// The points left to right, the smallest at the bottom. A flat line runs through the middle.
struct Sparkline: Shape {
    var points: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard points.count > 1, let low = points.min(), let high = points.max() else { return path }
        for (i, v) in points.enumerated() {
            let y = high > low ? (v - low) / (high - low) : 0.5
            let p = CGPoint(x: rect.minX + rect.width * Double(i) / Double(points.count - 1), y: rect.maxY - rect.height * y)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        return path
    }
}
