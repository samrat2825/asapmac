import SwiftUI

struct ServerSettings: View {
    let onChange: () -> Void
    @State private var store = ServerStore.shared
    @State private var selected: UUID?
    @State private var draft = ServerProfile()
    @State private var token = ""
    @State private var message = ""
    @State private var testing = false
    @State private var testID = UUID()

    var body: some View {
        Form {
            Section("Servers") {
                HStack {
                    Picker("Profile", selection: $selected) {
                        Text("New server").tag(nil as UUID?)
                        ForEach(store.profiles) { Text($0.title).tag(Optional($0.id)) }
                    }
                    Button("Add") { selected = nil; reset(nil) }
                    Button("Remove", role: .destructive) { remove() }.disabled(selected == nil)
                }
                TextField("Display name", text: $draft.name)
                Picker("Connection", selection: $draft.source) {
                    ForEach(ServerSource.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
                if draft.source == .ssh {
                    TextField("SSH alias or user@host", text: $draft.destination)
                    TextField("SSH port (0 = config)", value: $draft.port, format: .number.grouping(.never))
                    Text("First connect through Terminal to verify the host key. MacPad uses your existing SSH config, keys and agent. Linux hosts only; root filesystem is monitored.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    TextField("Base URL", text: $draft.endpoint, prompt: Text("https://prometheus.example.com"))
                    TextField("Instance label", text: $draft.instance, prompt: Text("host:9100"))
                    TextField("Job (optional)", text: $draft.job)
                    TextField("Disk mount point", text: $draft.mount)
                    SecureField("Bearer token (optional)", text: $token)
                    Text("Requires Prometheus with Linux node exporter metrics. Use HTTPS for tokens; avoid exposing unauthenticated HTTP endpoints publicly.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Picker("Refresh interval", selection: $draft.interval) {
                    ForEach([5, 15, 30, 60], id: \.self) { Text("\($0) seconds").tag($0) }
                }
            }
            Section {
                HStack {
                    Button("Test connection") { test() }.disabled(testing)
                    Button("Save server") { save() }.buttonStyle(.borderedProminent).disabled(testing)
                    Spacer()
                    if testing { ProgressView().controlSize(.small) }
                }
                if !message.isEmpty { Text(message).font(.caption).textSelection(.enabled) }
                Text("Server Monitor is on the shelf. It polls only while its card is visible. Saved API tokens are stored in Keychain.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onChange(of: selected) { if selected != draft.id { reset(selected) } }
        .onDisappear { testID = UUID(); testing = false }
    }

    private func reset(_ id: UUID?) {
        testID = UUID()
        testing = false
        draft = store.profiles.first { $0.id == id } ?? ServerProfile()
        token = ""
        message = ""
        if id != nil, draft.source == .prometheus {
            do { token = try ServerSecrets.read(draft.id) }
            catch { message = error.localizedDescription }
        }
    }

    private func save() {
        do {
            try store.save(draft, token: draft.source == .prometheus ? token : "")
            selected = draft.id
            reset(selected)
            message = "Saved. Open Server Monitor on the shelf."
            onChange()
        } catch { message = error.localizedDescription }
    }

    private func remove() {
        guard let selected else { return }
        do {
            try store.remove(selected)
            self.selected = nil
            reset(nil)
            onChange()
        } catch { message = error.localizedDescription }
    }

    private func test() {
        let profile = draft
        let credential = profile.source == .prometheus ? token : ""
        let id = UUID()
        testID = id
        testing = true
        message = "Connecting…"
        Task { @MainActor in
            do {
                let reading = try await ServerClient.read(profile, token: credential)
                guard testID == id else { return }
                message = "Connected · CPU \(Int(reading.cpu.rounded()))% · RAM \(Int(reading.memoryPercent.rounded()))% · Disk \(Int(reading.diskPercent.rounded()))%"
            } catch {
                guard testID == id else { return }
                message = error.localizedDescription
            }
            testing = false
        }
    }
}
