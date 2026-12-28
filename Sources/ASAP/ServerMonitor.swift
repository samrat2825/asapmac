import SwiftUI

@Observable final class ServerStore {
    static let shared = ServerStore()
    private(set) var profiles: [ServerProfile] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: "serverMonitor.profiles"),
           let decoded = try? JSONDecoder().decode([ServerProfile].self, from: data) { profiles = decoded }
    }

    func save(_ profile: ServerProfile, token: String) throws {
        try profile.validate(token: token)
        try ServerSecrets.write(profile.source == .prometheus ? token : "", for: profile.id)
        var next = profiles
        if let i = next.firstIndex(where: { $0.id == profile.id }) { next[i] = profile }
        else { next.append(profile) }
        try persist(next)
    }

    func remove(_ id: UUID) throws {
        try ServerSecrets.write("", for: id)
        try persist(profiles.filter { $0.id != id })
    }

    private func persist(_ next: [ServerProfile]) throws {
        let data = try JSONEncoder().encode(next)
        UserDefaults.standard.set(data, forKey: "serverMonitor.profiles")
        profiles = next
    }
}

struct ServerStatus: Equatable {
    var reading: ServerReading?
    var updated: Date?
    var error: String?
    var refreshing = false   // asked for by hand, no answer yet
}

/// A notch card listing every server, with polling confined to the lifetime of the visible card.
@Observable final class ServerMonitor {
    private(set) var open = false
    private(set) var profiles: [ServerProfile] = []   // fixed while open: changing Settings closes the card
    private(set) var status: [UUID: ServerStatus] = [:]
    @ObservationIgnored private var panel: NotchPanel?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var hidden = false
    @ObservationIgnored var onClose: () -> Void = {}

    func toggle() {
        if open { close(); return }
        open = true
        hidden = false
        profiles = ServerStore.shared.profiles
        status = [:]
        panel = NotchPanel(size: CGSize(width: ServerCard.width, height: ServerCard.height(profiles.count)), drop: 16, fitted: true)
        show()
        start()
    }

    func close() {
        guard open else { return }
        open = false
        stop()
        panel?.hide()
        onClose()
    }

    func contains(_ point: NSPoint) -> Bool { panel?.contains(point) == true }

    func setHidden(_ on: Bool) {
        guard open, hidden != on else { return }
        hidden = on
        if on { stop(); panel?.hide() }
        else { show(); start() }
    }

    func refresh() {
        stop()
        for id in status.keys { status[id]?.refreshing = true }   // the rows say "Updating…" until the answer
        start()
    }

    private func show() { panel?.show { ServerMonitorView(model: self) } }

    private func stop() {
        generation = UUID()
        tasks.forEach { $0.cancel() }
        tasks = []
    }

    private func start() {
        guard open, !hidden, tasks.isEmpty else { return }
        let version = generation
        tasks = profiles.map { profile in
            Task { @MainActor [weak self] in
                let token: String
                do { token = profile.source == .prometheus ? try ServerSecrets.read(profile.id) : "" }
                catch {
                    guard let self, self.generation == version else { return }
                    self.status[profile.id, default: ServerStatus()].error = error.localizedDescription
                    return
                }
                while !Task.isCancelled {
                    do {
                        let reading = try await ServerClient.read(profile, token: token)
                        guard let self, !Task.isCancelled, self.generation == version else { return }
                        self.status[profile.id] = ServerStatus(reading: reading, updated: Date())
                    } catch {
                        guard let self, !Task.isCancelled, self.generation == version else { return }
                        self.status[profile.id, default: ServerStatus()].error = error.localizedDescription
                        self.status[profile.id]?.refreshing = false
                    }
                    do { try await Task.sleep(nanoseconds: UInt64(profile.interval) * 1_000_000_000) }
                    catch { return }
                }
            }
        }
    }
}

struct ServerMonitorView: View {
    var model: ServerMonitor

    var body: some View {
        ServerCard(profiles: model.profiles, status: model.status) { model.refresh() }
    }
}

/// Figma's "Servers" card: a row per server with CPU, memory and disk rings.
struct ServerCard: View {
    let profiles: [ServerProfile]
    let status: [UUID: ServerStatus]
    let refresh: () -> Void

    @Environment(\.accessibilityReduceMotion) private var still
    private static let visible = 4   // more servers scroll
    static let width = 455.0
    static func height(_ count: Int) -> CGFloat { CGFloat(87 + 71 * min(max(count, 1), visible)) }

    private static let grey = Color(white: 0x71 / 255), faint = Color(white: 0x8E / 255)

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                SVGIcon(name: "servers-server")
                Text("Servers").font(Theme.font(12)).foregroundStyle(Self.grey).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: refresh) { refreshIcon.frame(width: 20, height: 20).contentShape(Rectangle()) }
                    .buttonStyle(.plain).disabled(profiles.isEmpty).accessibilityLabel("Refresh servers")
            }.frame(height: 20)
            VStack(alignment: .trailing, spacing: 8) {
                if profiles.isEmpty {
                    Text("Add a server in Settings → Servers.").font(Theme.font(12)).foregroundStyle(Self.faint)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HStack(spacing: 8) {
                        column("CPU")
                        column("Memory")
                        column("Disks")
                    }.frame(height: 20)
                    if profiles.count > Self.visible { ScrollView { rows }.scrollIndicators(.never) } else { rows }
                }
            }
            .padding(12)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.line, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .foregroundStyle(.white)
        .background(.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    /// Turns while an asked-for reading is on its way.
    private var refreshIcon: some View {
        let turning = !still && status.values.contains { $0.refreshing }
        return TimelineView(.animation(paused: !turning)) { clock in
            SVGIcon(name: "servers-refresh")
                .rotationEffect(.degrees(turning ? clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360 : 0))
        }
    }

    private func column(_ title: String) -> some View {
        Text(title).font(Theme.font(14, .medium)).foregroundStyle(Self.faint).frame(width: 80)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(profiles) { profile in
                row(profile, status[profile.id] ?? ServerStatus())
                if profile.id != profiles.last?.id {
                    Theme.outline.frame(height: 1).padding(.top, 8).padding(.bottom, 12)
                }
            }
        }
    }

    private func row(_ profile: ServerProfile, _ s: ServerStatus) -> some View {
        let failed = s.error != nil
        let time = s.updated.map { $0.formatted(date: .omitted, time: .shortened) }
        let note = s.refreshing ? "Updating…" : failed ? "Unavailable" + (time.map { " · last \($0)" } ?? "")
            : time.map { "Updated \($0) (\(profile.interval)s)" } ?? "Connecting…"
        return HStack(spacing: 0) {
            HStack(alignment: .top, spacing: 4) {
                Circle().fill(failed ? .orange : s.reading == nil ? Self.faint : Color(red: 0x32 / 255, green: 0x8F / 255, blue: 0x6F / 255))
                    .overlay { if !failed && s.reading != nil { Circle().strokeBorder(Color(red: 0xBE / 255, green: 0xE9 / 255, blue: 0xDA / 255)) } }
                    .frame(width: 10, height: 10).padding(3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(profile.title).font(Theme.font(20, .medium)).foregroundStyle(Theme.text).lineLimit(1)
                        .minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true).frame(height: 16)
                    Text(note).font(Theme.font(12)).foregroundStyle(Self.faint).lineLimit(1).minimumScaleFactor(0.8).frame(height: 18)
                }
            }
            .frame(width: 143, alignment: .leading)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if let error = s.error, s.reading == nil {
                Text(error).font(Theme.font(12)).foregroundStyle(.orange).lineLimit(2).minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center).frame(width: 256)
            } else {
                HStack(spacing: 8) {
                    gauge("CPU", s.reading?.cpu, detail: s.reading?.cores.map { "\($0) Cores" })
                    gauge("Memory", s.reading?.memoryPercent,
                          detail: s.reading.map { String(format: "%.2f/%.2f GB", $0.memoryUsed / 1e9, $0.memoryTotal / 1e9) })
                    gauge("Disk", s.reading?.diskPercent, detail: s.reading.map { String(format: "%.0fGB", $0.diskTotal / 1e9) })
                }
                .opacity(failed ? 0.5 : 1)
            }
        }
        .frame(height: 50)
        .help(s.error ?? "")
    }

    /// Figma's half ring, filling left to right over the top.
    private func gauge(_ name: String, _ percent: Double?, detail: String?) -> some View {
        let value = min(max((percent ?? 0) / 100, 0), 1)
        return VStack(spacing: 4) {
            ZStack {
                arc(1, Color(white: 0x39 / 255))
                arc(value, .white).opacity(value > 0 ? 1 : 0)
                    .animation(still ? nil : .smooth(duration: 0.4), value: value)
                (Text(percent.map { "\(Int($0.rounded()))" } ?? "–").font(Theme.font(14, .bold))
                    + Text(percent == nil ? "" : "%").font(Theme.font(12, .bold)).foregroundStyle(Self.grey))
                    .monospacedDigit().position(x: 25, y: 21)
            }
            .frame(width: 50, height: 28)
            Text(detail ?? " ").font(Theme.font(12)).foregroundStyle(Self.faint).lineLimit(1).minimumScaleFactor(0.7).frame(height: 18)
        }
        .frame(width: 80)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(percent.map { "\(Int($0.rounded())) percent" + (detail.map { ", \($0)" } ?? "") } ?? "Not available")
    }

    private func arc(_ value: Double, _ color: Color) -> some View {
        Circle().trim(from: 0.5, to: 0.5 + value / 2).stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .frame(width: 44, height: 44).position(x: 25, y: 25)
    }
}
