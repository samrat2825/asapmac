import SwiftUI

/// A ring that fills from empty when its number arrives.
private struct SweptRing: View {
    let part: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Circle().trim(from: 0, to: shown || still ? part : 0).stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
            .onAppear { withAnimation(.easeOut(duration: 0.5)) { shown = true } }
    }
}

/// The placeholders breathe while the numbers are on their way.
private struct Pulse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        if still { content }
        else { content.phaseAnimator([1, 0.4]) { view, opacity in view.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.7) } }
    }
}

/// What is left of the subscriptions' limits, on a card under the notch. Claude's from Claude Code's own `/usage`,
/// ChatGPT's from the `codex` tool inside its app. Neither asks a model, so looking costs nothing.
// shortcut: ChatGPT reports the limits of its coding agent (Codex); it offers none for ordinary chats.
@Observable final class AILimits {
    struct Window: Equatable { let left: Int; let resets: Date? }
    struct Limits: Equatable { let session: Window?; let week: Window? }
    enum State: Equatable { case loading, loaded(Limits), failed(String) }

    private(set) var open = false
    private(set) var state = State.loading
    private(set) var chatGPT = State.loading
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var codex: Process?
    @ObservationIgnored let codexPath = AILimits.findCodex()      // nil: no ChatGPT row
    @ObservationIgnored private lazy var card = NotchPanel(size: CGSize(width: 455, height: height), drop: 16, fitted: true)
    var height: CGFloat { codexPath == nil ? 161 : 209 }

    func toggle() {
        if open { close(); return }
        open = true
        card.show { AILimitsView(model: self) }
        refresh()
    }

    func close() {
        guard open else { return }
        open = false
        stop()
        card.hide()
    }

    func contains(_ p: NSPoint) -> Bool { card.contains(p) }
    func setHidden(_ on: Bool) { guard open else { return }; on ? card.hide() : card.show { AILimitsView(model: self) } }

    func refresh() {
        stop()
        refreshChatGPT()
        state = .loading
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        // An app started from Finder has next to no PATH, so look where the installers put it.
        let places = ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "\(home)/.claude/local/claude"]
        guard let claude = places.first(where: FileManager.default.isExecutableFile) else { state = .failed("Claude Code is not installed"); return }
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: claude)
        // No saved session, no MCP servers, no hooks: only the numbers.
        p.arguments = ["-p", "/usage", "--no-session-persistence", "--strict-mcp-config", "--settings", #"{"disableAllHooks":true}"#]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "\((claude as NSString).deletingLastPathComponent):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        p.environment = env
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { state = .failed("Couldn’t start Claude Code"); return }
        process = p
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { if p.isRunning { p.terminate() } }
        DispatchQueue.global().async { [weak self] in
            let data = pipe.fileHandleForReading.readDataToEndOfFile()   // before waiting: a full pipe would stall it
            p.waitUntilExit()
            DispatchQueue.main.async {
                guard let self, self.process === p else { return }   // closed or refreshed since
                self.process = nil
                self.state = Self.parse(String(decoding: data, as: UTF8.self)).map(State.loaded) ?? .failed("No limits to show. Is Claude Code signed in with a subscription?")
            }
        }
    }

    private static func findCodex() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex")?.path
        let places = [app.map { "\($0)/Contents/Resources/codex-cli/bin/codex" }, "\(home)/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex"]
        return places.compactMap { $0 }.first(where: FileManager.default.isExecutableFile)
    }

    /// `codex app-server` talks in lines of JSON: say hello, ask for the limits, read until the answer.
    private func refreshChatGPT() {
        guard let codexPath else { return }
        chatGPT = .loading
        let p = Process(), input = Pipe(), output = Pipe()
        p.executableURL = URL(fileURLWithPath: codexPath)
        p.arguments = ["app-server"]
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        p.standardInput = input
        p.standardOutput = output
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { chatGPT = .failed("Couldn’t start ChatGPT’s tool"); return }
        codex = p
        let ask = """
        {"id":0,"method":"initialize","params":{"clientInfo":{"name":"asap","version":"1.0"}}}
        {"method":"initialized"}
        {"id":1,"method":"account/rateLimits/read"}

        """
        try? input.fileHandleForWriting.write(contentsOf: Data(ask.utf8))
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { if p.isRunning { p.terminate() } }
        DispatchQueue.global().async { [weak self] in
            var buffer = Data(), found: Limits?, answered = false
            while !answered {
                let chunk = output.fileHandleForReading.availableData
                if chunk.isEmpty { break }   // it quit, or was stopped
                buffer.append(chunk)
                while let end = buffer.firstIndex(of: 10) {
                    let line = buffer.subdata(in: buffer.startIndex..<end)
                    buffer.removeSubrange(buffer.startIndex...end)
                    if let reply = Self.reply(line) { answered = true; found = reply.limits }
                }
            }
            p.terminate()
            DispatchQueue.main.async {
                guard let self, self.codex === p else { return }
                self.codex = nil
                self.chatGPT = found.map(State.loaded) ?? .failed("Sign in to ChatGPT to see its limits")
            }
        }
    }

    /// The answer to our question, or nil for any other line. Its limits are nil when it says no.
    static func reply(_ line: Data) -> (limits: Limits?, Void)? {
        guard let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any], json["id"] as? Int == 1 else { return nil }
        let rates = (json["result"] as? [String: Any])?["rateLimits"] as? [String: Any]
        var session: Window?, week: Window?
        for key in ["primary", "secondary"] {
            guard let w = rates?[key] as? [String: Any], let used = (w["usedPercent"] as? NSNumber)?.doubleValue else { continue }
            let window = Window(left: max(100 - Int(used.rounded()), 0),
                                resets: (w["resetsAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) })
            // A day or less is a session; anything longer goes under the period.
            if (w["windowDurationMins"] as? Int ?? .max) <= 1440 { session = window } else { week = window }
        }
        return (session == nil && week == nil ? nil : Limits(session: session, week: week), ())
    }

    private func stop() {
        process?.terminate()
        process = nil
        codex?.terminate()
        codex = nil
    }

    static func parse(_ text: String, now: Date = Date()) -> Limits? {
        func window(_ label: String) -> Window? {
            guard let line = text.split(separator: "\n").first(where: { $0.hasPrefix(label) }),
                  let m = line.firstMatch(of: #/: (\d+)% used(?: · resets (.+))?/#), let used = Int(m.1) else { return nil }
            return Window(left: max(100 - used, 0), resets: m.2.flatMap { date(String($0), now: now) })
        }
        let limits = Limits(session: window("Current session"), week: window("Current week (all models)"))
        return limits.session == nil && limits.week == nil ? nil : limits
    }

    /// "Dec 27 at 12pm (Asia/Calcutta)", with a year when it is not this one and no day when it is today.
    private static func date(_ text: String, now: Date) -> Date? {
        var s = text.replacingOccurrences(of: " at ", with: " "), zone = TimeZone.current
        if let m = s.firstMatch(of: #/ \((.+)\)$/#) {
            zone = TimeZone(identifier: String(m.1)) ?? zone
            s.removeSubrange(m.range)
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        f.defaultDate = calendar.startOfDay(for: now)   // what the text leaves out: this year, today, on the hour
        for format in ["MMM d, yyyy h:mma", "MMM d, yyyy ha", "MMM d h:mma", "MMM d ha", "h:mma", "ha"] {
            f.dateFormat = format
            if let d = f.date(from: s) { return d }
        }
        return nil
    }
}

struct AILimitsView: View {
    var model: AILimits

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(red: 0.55, green: 0.27, blue: 0.96)).accessibilityHidden(true)
                Text("AI Usage Tracker").font(.system(size: 14)).foregroundStyle(.gray)
                Spacer()
                button("arrow.triangle.2.circlepath", "Refresh") { model.refresh() }
                    .disabled(model.state == .loading).opacity(model.state == .loading ? 0.3 : 0.7)
            }
            .padding(.horizontal, 4).frame(height: 24)
            VStack(spacing: 10) {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                    GridRow {
                        Text("Remaining").frame(width: Self.nameColumn, alignment: .leading)
                        Text("Session").frame(width: Self.sessionColumn, alignment: .leading)
                        Text("Period").frame(width: Self.periodColumn, alignment: .leading)
                    }
                    .foregroundStyle(.gray)
                    row("Claude", "com.anthropic.claudefordesktop", model.state)
                    if model.codexPath != nil {
                        Rectangle().fill(.white.opacity(0.1)).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                        row("ChatGPT", "com.openai.codex", model.chatGPT)
                    }
                }
            }
            .font(.system(size: 14))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
        .foregroundStyle(.white)
        .frame(width: 455, height: model.height)
        .background(.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func row(_ name: String, _ app: String, _ state: AILimits.State) -> some View {
        GridRow {
            HStack(spacing: 10) {
                // The installed app's own icon, so no logo is shipped with ASAP.
                if let icon = ActionSpec.openApp(app).appIcon { Image(nsImage: icon).resizable().frame(width: 38, height: 38) }
                else { Image(systemName: "sparkle").font(.system(size: 22)).frame(width: 38, height: 38) }
                Text(name).font(.system(size: 18, weight: .bold))
            }
            .frame(width: Self.nameColumn, alignment: .leading)
            switch state {
            case .loading:
                skeleton(Self.sessionColumn).accessibilityLabel("Reading \(name)’s limits")
                skeleton(Self.periodColumn).accessibilityHidden(true)
            case .failed(let why): Text(why).foregroundStyle(.gray).lineLimit(2).frame(width: Self.sessionColumn + Self.periodColumn + 14, alignment: .leading).gridCellColumns(2)
            case .loaded(let limits):
                cell(limits.session, "session", format: "HH:mm", width: Self.sessionColumn)
                cell(limits.week, "period", format: "EEE HH:mm", width: Self.periodColumn)
            }
        }
        .frame(height: 38)
    }

    /// The columns keep these widths whatever is in them, so nothing moves as each row's numbers arrive.
    private static let nameColumn: CGFloat = 128, sessionColumn: CGFloat = 108, periodColumn: CGFloat = 131

    /// A ring and a reset time still to come, the size of the real ones.
    private func skeleton(_ width: CGFloat) -> some View {
        HStack(spacing: 8) {
            Circle().stroke(.white.opacity(0.1), lineWidth: 3).frame(width: 38, height: 38)
            Capsule().fill(.white.opacity(0.1)).frame(width: 56, height: 10)
        }
        .frame(width: width, alignment: .leading)
        .modifier(Pulse())
        .accessibilityElement(children: .ignore)
    }

    @ViewBuilder private func cell(_ window: AILimits.Window?, _ name: String, format: String, width: CGFloat) -> some View {
        if let window {
            HStack(spacing: 8) {
                ZStack {
                    Circle().stroke(.white.opacity(0.2), lineWidth: 3)
                    SweptRing(part: Double(window.left) / 100)
                    Text("\(window.left)").font(.system(size: 12, weight: .bold)).monospacedDigit()
                }
                .frame(width: 38, height: 38)
                if let resets = window.resets {
                    // A weekday says nothing about a day more than a week off.
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 11))
                        Text(Self.time(resets, resets.timeIntervalSinceNow > 7 * 86400 ? "d MMM" : format))
                    }
                    .foregroundStyle(.gray)
                }
            }
            .fixedSize()
            .frame(width: width, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(window.left) percent of the \(name) left")
        } else {
            Text("–").foregroundStyle(.gray).frame(width: width, alignment: .leading)
        }
    }

    private static func time(_ date: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f.string(from: date).lowercased()
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
