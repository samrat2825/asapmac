import AppKit
import SwiftUI

/// What is typed into the Servers page.
struct ServerForm {
    var selected: UUID?
    var draft = ServerProfile()
    var token = ""
    var manual = false   // typing the address instead of picking a host from ~/.ssh/config
}

struct ServerSettings: View {
    @Binding var form: ServerForm
    let onChange: () -> Void
    @State private var store = ServerStore.shared
    @State private var result = ServerResult.testing
    @State private var showing = false
    @State private var testing: Task<Void, Never>?
    @State private var aliases: [String] = []
    private static let manually = "*"   // never an alias

    private var byHand: Bool { form.manual || aliases.isEmpty }

    /// A host from the config brings its own address, user, port and key.
    private var host: Binding<String> {
        Binding(get: { byHand ? Self.manually : form.draft.destination },
                set: {
                    form.manual = $0 == Self.manually
                    if !form.manual { form.draft.destination = $0; form.draft.port = 0 }
                })
    }

    var body: some View {
        SettingsPage {
            SettingsSection(title: "Servers") {
                SettingsCard {
                    SettingsRow(title: "Profile") {
                        Dropdown(name: "Profile", selection: $form.selected, options: [nil] + store.profiles.map { Optional($0.id) }, width: 220) { id in
                            store.profiles.first { $0.id == id }?.title ?? "New server"
                        }
                        Button("Add") { form.selected = nil; reset(nil) }.buttonStyle(SettingsButton(kind: .filled))
                        Button("Remove", role: .destructive) { remove() }.buttonStyle(SettingsButton()).disabled(form.selected == nil)
                    }
                    SettingsDivider()
                    SettingsRow(title: "Connect using", detail: form.draft.source == .ssh
                        ? "Log in with your SSH key. Nothing to install on the server."
                        : "Read from a Prometheus you already run.") {
                        Dropdown(name: "Connection", selection: $form.draft.source, options: Array(ServerSource.allCases), width: 220) { $0.title }
                    }
                    SettingsDivider()
                    if form.draft.source == .ssh {
                        if !aliases.isEmpty {
                            SettingsRow(title: "SSH host", detail: "From ~/.ssh/config, with its address, user, port and key") {
                                Dropdown(name: "SSH host", selection: host, options: (form.draft.destination.isEmpty ? [""] : []) + aliases + [Self.manually], width: 220) {
                                    $0 == Self.manually ? "Enter manually" : $0.isEmpty ? "Choose a host" : $0
                                }
                            }
                        }
                        if byHand {
                            if !aliases.isEmpty { SettingsDivider() }
                            row("Server address", "IP address, hostname or SSH config alias", $form.draft.address, "203.0.113.10")
                            SettingsDivider()
                            row("Username", "Cloud images often use ubuntu or ec2-user. Blank uses your SSH config or Mac username.", $form.draft.user, "ubuntu")
                            SettingsDivider()
                            row("Port", "Blank uses 22 or your SSH config", port, "22")
                        }
                    } else {
                        row("Prometheus URL", "Where its web page opens", $form.draft.endpoint, "https://prometheus.example.com")
                        SettingsDivider()
                        row("Instance", "The instance label of the server, listed under Status → Targets", $form.draft.instance, "host:9100")
                        SettingsDivider()
                        row("Job (optional)", "Only if two jobs share an instance", $form.draft.job, "node")
                        SettingsDivider()
                        row("Disk mount point", "/ is the main disk", $form.draft.mount, "/")
                        SettingsDivider()
                        SettingsRow(title: "Bearer token (optional)", detail: "Needs HTTPS. Saved in Keychain.") {
                            SecureField("Bearer token", text: $form.token, prompt: Text("")).labelsHidden().field().frame(width: 320)
                        }
                    }
                    SettingsDivider()
                    row("Display name (optional)", "Shown on the Servers card", $form.draft.name, "My server")
                    SettingsDivider()
                    SettingsRow(title: "Refresh interval") {
                        Dropdown(name: "Refresh interval", selection: $form.draft.interval, options: [5, 15, 30, 60], width: 220) { "\($0) seconds" }
                    }
                }
            }
            SettingsSection(title: "Before you test") {
                SettingsCard {
                    if form.draft.source == .ssh {
                        note("1.  You need a Linux server that you log in to with an SSH key. Passwords aren't supported.")
                        note("2.  Run this once in Terminal. Type yes if it asks to trust the server, and check that you get logged in.")
                        if form.draft.address.isEmpty { note("Choose or enter a server above to get your command.") }
                        else { CopyBox(text: form.draft.terminalCommand) }
                        note("3.  Come back and press Test connection.")
                        DisclosureGroup("I have a .pem key file") {
                            VStack(alignment: .leading, spacing: 8) {
                                note("Move it to ~/.ssh, run chmod 400 on it, and add this to ~/.ssh/config with your file's name. Then use my-server as the address and clear the username and port.")
                                CopyBox(text: form.draft.configEntry)
                            }.padding(.top, 8)
                        }.font(Theme.font(14, .medium))
                    } else {
                        note("Your Prometheus must already collect Linux node exporter metrics from the server. Don't expose it publicly without authentication.")
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Button("Test connection") { test() }.buttonStyle(SettingsButton())
                    Button("Save server") { save() }.buttonStyle(SettingsButton(kind: .primary))
                }
                note("Server Monitor is on the shelf. It checks servers only while its card is visible.")
            }
        }
        .sheet(isPresented: $showing, onDismiss: close) {
            ServerResultSheet(result: result, profile: form.draft, retry: test, close: close)
        }
        .onChange(of: form.selected) { if form.selected != form.draft.id { reset(form.selected) } }
        .onAppear {
            let config = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".ssh/config")
            aliases = ServerProfile.sshAliases((try? String(contentsOf: config, encoding: .utf8)) ?? "")
            // A server saved by address opens with its fields showing.
            if !form.draft.destination.isEmpty, !aliases.contains(form.draft.destination) { form.manual = true }
        }
        .onDisappear { close() }
    }

    private var port: Binding<String> {
        Binding(get: { form.draft.port == 0 ? "" : String(form.draft.port) },
                set: { form.draft.port = Int($0.filter(\.isNumber).prefix(5)) ?? 0 })
    }

    private func row(_ title: String, _ detail: String, _ text: Binding<String>, _ example: String) -> some View {
        SettingsRow(title: title, detail: detail) {
            TextField(title, text: text, prompt: Text(verbatim: example)).labelsHidden().field().frame(width: 320)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(Theme.font(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func close() {
        testing?.cancel()
        testing = nil
        showing = false
    }

    private func show(_ new: ServerResult) {
        result = new
        showing = true
    }

    private func reset(_ id: UUID?) {
        close()
        form.draft = store.profiles.first { $0.id == id } ?? ServerProfile()
        form.token = ""
        form.manual = !form.draft.destination.isEmpty && !aliases.contains(form.draft.destination)
        if id != nil, form.draft.source == .prometheus {
            do { form.token = try ServerSecrets.read(form.draft.id) }
            catch { show(.failure("Couldn't read the token", error)) }
        }
    }

    private func save() {
        do {
            try store.save(form.draft, token: form.draft.source == .prometheus ? form.token : "")
            form.selected = form.draft.id
            reset(form.selected)
            show(.saved)
            onChange()
        } catch { show(.failure("Couldn't save", error)) }
    }

    private func remove() {
        guard let selected = form.selected else { return }
        do {
            try store.remove(selected)
            form.selected = nil
            reset(nil)
            onChange()
        } catch { show(.failure("Couldn't remove", error)) }
    }

    private func test() {
        let profile = form.draft
        let credential = profile.source == .prometheus ? form.token : ""
        testing?.cancel()
        show(.testing)
        testing = Task { @MainActor in
            do {
                let reading = try await ServerClient.read(profile, token: credential)
                if !Task.isCancelled { show(.success(reading)) }
            } catch {
                if !Task.isCancelled { show(.failure("Couldn't connect", error)) }
            }
        }
    }
}

enum ServerResult {
    case testing, saved
    case success(ServerReading)
    case failure(String, Error)
}

/// A command or config block with a button that copies it.
private struct CopyBox: View {
    let text: String
    @State private var copied: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(text).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            Button(copied == text ? "Copied" : "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                copied = text
            }.buttonStyle(SettingsButton(size: 12))
        }
        .padding(12)
        .background(Theme.line, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// The popup for testing, success and failure.
struct ServerResultSheet: View {
    let result: ServerResult
    let profile: ServerProfile
    let retry: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            switch result {
            case .testing:
                ProgressView().controlSize(.large).frame(height: 56)
                heading("Connecting…", profile.source == .ssh ? profile.destination : profile.instance)
                buttons { Button("Cancel", action: close).keyboardShortcut(.cancelAction) }
            case .saved:
                badge("checkmark", .green)
                heading("Server saved", "Open Server Monitor on the shelf to see it.")
                buttons { done }
            case .success(let reading):
                badge("checkmark", .green)
                heading("Connected", "\(profile.title) is reachable.")
                HStack(spacing: 8) {
                    tile("CPU", reading.cpu)
                    tile("Memory", reading.memoryPercent)
                    tile("Disk", reading.diskPercent)
                }
                buttons { done }
            case .failure(let title, let error):
                badge("xmark", .red)
                if case ServerError.ssh(let failure) = error {
                    heading(failure.title, failure.fix)
                    switch failure {
                    case .denied: CopyBox(text: profile.configEntry)
                    case .unknownKey, .other: CopyBox(text: profile.terminalCommand)
                    default: EmptyView()
                    }
                } else {
                    heading(title, error.localizedDescription)
                }
                buttons {
                    Button("Close", action: close).buttonStyle(SettingsButton(size: 14)).keyboardShortcut(.cancelAction)
                    if title == "Couldn't connect" {
                        Button("Try again", action: retry).buttonStyle(SettingsButton(kind: .primary, size: 14)).keyboardShortcut(.defaultAction)
                    }
                }
            }
        }
        .padding(24).frame(width: 440)
        .foregroundStyle(.white)
        .background(.black)
        .environment(\.colorScheme, .dark)
    }

    private var done: some View {
        Button("Done", action: close).buttonStyle(SettingsButton(kind: .primary, size: 14)).keyboardShortcut(.defaultAction)
    }

    private func badge(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 26, weight: .bold)).foregroundStyle(color)
            .frame(width: 56, height: 56).background(color.opacity(0.18), in: Circle()).accessibilityHidden(true)
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(Theme.font(16, .semibold)).accessibilityAddTraits(.isHeader)
            Text(detail).font(Theme.font(14)).foregroundStyle(Theme.detail).textSelection(.enabled)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ name: String, _ percent: Double) -> some View {
        VStack(spacing: 4) {
            Text("\(Int(percent.rounded()))%").font(Theme.font(20, .bold)).monospacedDigit()
            Text(name).font(Theme.font(12)).foregroundStyle(Theme.dim)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(Theme.line, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func buttons(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 12) { content() }.buttonStyle(SettingsButton(size: 14)).padding(.top, 8)
    }
}
