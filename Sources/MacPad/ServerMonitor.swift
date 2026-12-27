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

/// A notch card with polling confined to the lifetime of the visible card.
@Observable final class ServerMonitor {
    private(set) var open = false
    private(set) var profile: ServerProfile?
    private(set) var reading: ServerReading?
    private(set) var status = ""
    private(set) var updated: Date?
    private(set) var refreshing = false
    private(set) var failed = false
    @ObservationIgnored private var panel = NotchPanel(size: CGSize(width: 310, height: 240), drop: 16, fitted: true)
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var hidden = false
    @ObservationIgnored var onClose: () -> Void = {}

    var count: Int { ServerStore.shared.profiles.count }

    func toggle() {
        if open { close(); return }
        open = true
        hidden = false
        let profiles = ServerStore.shared.profiles
        let selected = UserDefaults.standard.string(forKey: "serverMonitor.selected")
        choose(profiles.first { $0.id.uuidString == selected } ?? profiles.first)
        panel.show { ServerMonitorView(model: self) }
    }

    func close() {
        guard open else { return }
        open = false
        stop()
        panel.hide()
        onClose()
    }

    func contains(_ point: NSPoint) -> Bool { panel.contains(point) }

    func setHidden(_ on: Bool) {
        guard open, hidden != on else { return }
        hidden = on
        if on { stop(); panel.hide() }
        else { panel.show { ServerMonitorView(model: self) }; start() }
    }

    func step(_ direction: Int) {
        let profiles = ServerStore.shared.profiles
        guard !profiles.isEmpty else { choose(nil); return }
        let i = profiles.firstIndex { $0.id == profile?.id } ?? 0
        choose(profiles[(i + direction + profiles.count) % profiles.count])
    }

    private func choose(_ next: ServerProfile?) {
        stop()
        profile = next
        reading = nil
        updated = nil
        failed = false
        status = next == nil ? "Add a server in Settings → Servers." : "Connecting…"
        if let next { UserDefaults.standard.set(next.id.uuidString, forKey: "serverMonitor.selected") }
        start()
    }

    private func stop() {
        generation = UUID()
        task?.cancel()
        task = nil
        refreshing = false
    }

    func refresh() { stop(); start() }

    private func start() {
        guard open, !hidden, task == nil, let profile else { return }
        let version = generation
        task = Task { @MainActor [weak self] in
            let token: String
            do { token = profile.source == .prometheus ? try ServerSecrets.read(profile.id) : "" }
            catch {
                guard let self, self.generation == version else { return }
                self.status = error.localizedDescription
                self.failed = true
                self.task = nil
                return
            }
            while !Task.isCancelled {
                guard let self, self.generation == version else { return }
                self.refreshing = true
                do {
                    let next = try await ServerClient.read(profile, token: token)
                    guard !Task.isCancelled, self.generation == version else { return }
                    self.reading = next
                    self.updated = Date()
                    self.status = "Online"
                    self.failed = false
                } catch {
                    guard !Task.isCancelled, self.generation == version else { return }
                    self.status = error.localizedDescription
                    self.failed = true
                }
                self.refreshing = false
                do { try await Task.sleep(nanoseconds: UInt64(profile.interval) * 1_000_000_000) }
                catch { return }
            }
        }
    }
}

struct ServerMonitorView: View {
    var model: ServerMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "server.rack").foregroundStyle(.cyan)
                Text(model.profile?.title ?? "Server Monitor").font(.headline).lineLimit(1)
                Spacer(minLength: 2)
                if model.count > 1 {
                    Button { model.step(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Previous server")
                    Button { model.step(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next server")
                }
                if model.profile != nil {
                    Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(model.refreshing).accessibilityLabel("Refresh server")
                }
                Button { model.close() } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Close server monitor")
            }.buttonStyle(.plain)
            if let profile = model.profile {
                HStack {
                    Text(profile.source.title).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if model.refreshing { ProgressView().controlSize(.mini) }
                    Text(model.failed ? "Unavailable" : model.reading == nil ? "Connecting" : "Online")
                        .font(.caption).foregroundStyle(model.failed ? Color.orange : model.reading == nil ? Color.secondary : Color.green)
                }
                metric("CPU", symbol: "cpu", percent: model.reading?.cpu, detail: nil, color: .cyan)
                metric("Memory", symbol: "memorychip", percent: model.reading?.memoryPercent,
                       detail: model.reading.map { bytes($0.memoryUsed) + " / " + bytes($0.memoryTotal) }, color: .purple)
                metric("Disk", symbol: "internaldrive", percent: model.reading?.diskPercent,
                       detail: model.reading.map { bytes($0.diskUsed) + " / " + bytes($0.diskTotal) }, color: .mint)
                Spacer(minLength: 0)
                if model.failed {
                    Text((model.reading == nil ? "" : "Last reading · ") + model.status)
                        .font(.caption2).foregroundStyle(.orange).lineLimit(3)
                } else {
                    HStack {
                        if let updated = model.updated { Text("Updated \(updated, style: .time)") }
                        else { Text("Waiting for metrics…") }
                        Spacer()
                        Text("Every \(profile.interval)s")
                    }.font(.caption2).foregroundStyle(.secondary)
                }
            } else {
                Spacer()
                Text(model.status).foregroundStyle(.secondary).font(.callout)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            }
        }
        .padding(12)
        .foregroundStyle(.white)
        .background(.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private func metric(_ title: String, symbol: String, percent: Double?, detail: String?, color: Color) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: symbol).foregroundStyle(color)
                Text(title)
                Spacer()
                if let detail { Text(detail).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) }
                Text(percent.map { "\(Int($0.rounded()))%" } ?? "–").monospacedDigit()
            }.font(.caption)
            ProgressView(value: min(max((percent ?? 0) / 100, 0), 1))
                .tint(color)
                .accessibilityLabel(title)
                .accessibilityValue(percent.map { "\(Int($0.rounded())) percent" } ?? "Not available")
        }
    }

    private func bytes(_ value: Double) -> String {
        // ByteCountFormatter's decimal units match most cloud dashboards.
        ByteCountFormatter.string(fromByteCount: Int64(min(max(value, 0), Double(Int64.max / 2))), countStyle: .file)
    }
}
