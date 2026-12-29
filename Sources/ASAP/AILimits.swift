import SwiftUI

/// A ring that fills from empty when its number arrives.
private struct SweptRing: View {
    let part: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Circle().inset(by: 2).trim(from: 0, to: shown || still ? part : 0).stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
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
/// ChatGPT's from the `codex` tool inside its app, and Gemini's from Antigravity's `agy usage --json`. None ask a model,
/// so looking costs nothing.
// shortcut: ChatGPT reports the limits of its coding agent (Codex); it offers none for ordinary chats.
@Observable final class AILimits {
    struct Window: Equatable { let left: Int; let resets: Date? }
    struct Limits: Equatable { let session: Window?; let week: Window? }
    enum State: Equatable { case loading, loaded(Limits), failed(String) }

    private(set) var open = false
    private(set) var state = State.loading
    private(set) var chatGPT = State.loading
    private(set) var gemini = State.loading
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var codex: Process?
    @ObservationIgnored private var agy: Process?
    @ObservationIgnored let codexPath = AILimits.findCodex()      // nil: no ChatGPT row
    @ObservationIgnored let agyPath = AILimits.findAgy()          // nil: no Gemini row
    @ObservationIgnored private lazy var card = NotchPanel(size: CGSize(width: 455, height: height), drop: 16, fitted: true)
    var height: CGFloat { 151 + CGFloat((codexPath != nil ? 1 : 0) + (agyPath != nil ? 1 : 0)) * 59 }   // as in Figma
    var isLoading: Bool { state == .loading || (codexPath != nil && chatGPT == .loading) || (agyPath != nil && gemini == .loading) }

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
        refreshGemini()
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
        agy?.terminate()
        agy = nil
    }

    private static func findAgy() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let places = ["\(home)/.local/bin/agy", "/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
        return places.first(where: FileManager.default.isExecutableFile)
    }

    private func refreshGemini() {
        guard let agyPath else { return }
        gemini = .loading
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: agyPath)
        p.arguments = ["usage", "--json"]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "\((agyPath as NSString).deletingLastPathComponent):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        p.environment = env
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { gemini = .failed("Couldn’t start Antigravity CLI"); return }
        agy = p
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { if p.isRunning { p.terminate() } }
        DispatchQueue.global().async { [weak self] in
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            DispatchQueue.main.async {
                guard let self, self.agy === p else { return }
                self.agy = nil
                self.gemini = Self.geminiLimits(from: data).map(State.loaded) ?? .failed("Sign in to Antigravity to see Gemini limits")
            }
        }
    }

    static func geminiLimits(from data: Data) -> Limits? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let groups = ((json["command"] as? [String: Any])?["data"] as? [String: Any])?["groups"] as? [[String: Any]]
            ?? json["groups"] as? [[String: Any]]
        guard let groups,
              let group = groups.first(where: { ($0["name"] as? String)?.localizedCaseInsensitiveContains("gemini") == true }) ?? groups.first,
              let buckets = group["buckets"] as? [[String: Any]] else { return nil }
        var session: Window?
        var week: Window?
        for b in buckets {
            let resets = (b["reset_time"] as? String).flatMap(isoDate)
            // Proto3 JSON omits 0.0; treat a bucket with a reset_time and no remaining_fraction as exhausted.
            guard let fraction = (b["remaining_fraction"] as? NSNumber)?.doubleValue ?? (resets != nil ? 0.0 : nil) else { continue }
            let w = Window(left: max(min(Int((fraction * 100).rounded()), 100), 0), resets: resets)
            let windowName = (b["window"] as? String ?? "").lowercased()
            let bucketId = (b["id"] as? String ?? "").lowercased()
            let isWeek = windowName == "weekly" || bucketId.contains("weekly")
            if isWeek {
                if week == nil || w.left < week!.left { week = w }
            } else if session == nil || w.left < session!.left {
                session = w
            }
        }
        return session == nil && week == nil ? nil : Limits(session: session, week: week)
    }

    private static func isoDate(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: text) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: text)
    }

    static func parse(_ text: String, now: Date = Date()) -> Limits? {
        func window(_ label: String) -> Window? {
            guard let line = text.split(separator: "\n").first(where: { $0.hasPrefix(label) }),
                  let m = line.firstMatch(of: #/: (\d+)% used(?:.*? · resets (.+))?/#), let used = Int(m.1) else { return nil }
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
    private static let dim = Color(white: 0x71 / 255), heading = Color(white: 0x8E / 255)
    private static let text = Color(white: 0xE3 / 255), track = Color(white: 0x39 / 255)

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 4) {
                SVGIcon(name: "ai-sparkles")
                Text("AI Usage Tracker").font(Theme.font(12)).foregroundStyle(Self.dim)
                Spacer()
                Button { model.refresh() } label: { SVGIcon(name: "ai-refresh").frame(width: 20, height: 20).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Refresh")
                    .disabled(model.isLoading).opacity(model.isLoading ? 0.3 : 1)
            }
            .frame(height: 20)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Remaining").frame(width: Self.nameColumn, alignment: .leading)
                    Text("Session").frame(width: Self.sessionColumn, alignment: .leading)
                    Text("Period").frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(Theme.font(14)).foregroundStyle(Self.heading)
                .padding(.horizontal, 14).frame(height: 21).padding(.bottom, 11)
                row("Claude", "ai-claude", .bold, model.state)
                if model.codexPath != nil {
                    Self.track.frame(height: 1).padding(.horizontal, 16).frame(height: 19)
                    row("ChatGPT", "ai-chatgpt", .medium, model.chatGPT)
                }
                if model.agyPath != nil {
                    Self.track.frame(height: 1).padding(.horizontal, 16).frame(height: 19)
                    row("Gemini", "ai-gemini", .medium, model.gemini)
                }
            }
            .padding(.top, 10).padding(.bottom, 9)
            .background(Color(white: 0x1C / 255), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .foregroundStyle(.white)
        .frame(width: 455, height: model.height, alignment: .top)
        .background(.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func row(_ name: String, _ logo: String, _ weight: Font.Weight, _ state: AILimits.State) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                if let image = Icons.logo(logo) {
                    Image(nsImage: image).resizable().frame(width: 38.8, height: 38.8).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityHidden(true)
                }
                Text(name).font(Theme.font(16, weight)).foregroundStyle(Self.text)
            }
            .frame(width: Self.nameColumn, alignment: .leading)
            switch state {
            case .loading:
                skeleton.accessibilityLabel("Reading \(name)’s limits").frame(width: Self.sessionColumn, alignment: .leading)
                skeleton.accessibilityHidden(true).frame(maxWidth: .infinity, alignment: .leading)
            case .failed(let why):
                Text(why).font(Theme.font(14)).foregroundStyle(Self.dim).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            case .loaded(let limits):
                cell(limits.session, "session", format: "HH:mm").frame(width: Self.sessionColumn, alignment: .leading)
                cell(limits.week, "period", format: "EEE HH:mm").frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, 14).padding(.trailing, 8)
        .frame(height: 40)
    }

    /// The columns keep these widths whatever is in them, so nothing moves as each row's numbers arrive.
    private static let nameColumn: CGFloat = 146, sessionColumn: CGFloat = 122

    /// A ring and a reset time still to come, the size of the real ones.
    private var skeleton: some View {
        HStack(spacing: 8) {
            Circle().inset(by: 2).stroke(Self.track, lineWidth: 4).frame(width: 38, height: 38)
            Capsule().fill(Self.track).frame(width: 52, height: 10)
        }
        .modifier(Pulse())
        .accessibilityElement(children: .ignore)
    }

    @ViewBuilder private func cell(_ window: AILimits.Window?, _ name: String, format: String) -> some View {
        if let window {
            HStack(spacing: 8) {
                ZStack {
                    Circle().inset(by: 2).stroke(Self.track, lineWidth: 4)
                    SweptRing(part: Double(window.left) / 100)
                    Text("\(window.left)").font(Theme.font(14, .bold)).foregroundStyle(Self.text)
                }
                .frame(width: 38, height: 38)
                if let resets = window.resets {
                    // A weekday says nothing about a day more than a week off.
                    HStack(spacing: 5) {
                        SVGIcon(name: "ai-reset")
                        Text(Self.time(resets, resets.timeIntervalSinceNow > 7 * 86400 ? "d MMM" : format)).font(Theme.font(14))
                    }
                    .foregroundStyle(Self.dim)
                }
            }
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(window.left) percent of the \(name) left")
        } else {   // the provider reports no such limit: the ring, greyed out and empty
            HStack(spacing: 8) {
                Circle().inset(by: 2).stroke(Self.track, lineWidth: 4).frame(width: 38, height: 38)
                Text("--").font(Theme.font(14)).foregroundStyle(Self.dim)   // where the reset time goes
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("No \(name) limit")
        }
    }

    private static func time(_ date: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f.string(from: date).lowercased()
    }
}
