import AppKit
import SwiftUI

/// The music cards: what Spotify plays, with the covers around it. Spotify is driven by AppleScript,
/// which needs no account; the covers of the coming songs need the Web API (SpotifyWeb).
@Observable final class Music {
    private(set) var reel = Reel()
    private(set) var playing = false
    private(set) var problem: String?
    private(set) var covers: [URL: NSImage] = [:]
    private(set) var open = false
    @ObservationIgnored private(set) var sounding = false        // Spotify last said it was playing
    @ObservationIgnored private let card = NotchPanel(size: CGSize(width: 460, height: 215), fitted: true)
    @ObservationIgnored private var pending: DispatchWorkItem?
    @ObservationIgnored private var allowed = false              // macOS lets us control Spotify
    @ObservationIgnored private var asking: Process?             // the permission question, one at a time
    @ObservationIgnored private var denied = false               // macOS said no: the media keys do the work
    @ObservationIgnored private var queued: String?              // a play or skip waiting for the permission
    @ObservationIgnored private var tries = 0                    // reads left while a just opened Spotify gets ready
    @ObservationIgnored private var seeded = false               // recently played was fetched since the cards opened
    @ObservationIgnored private var skip = (way: 0, guessed: false)
    @ObservationIgnored private var quiet = Date.distantPast     // our own skips are still landing
    @ObservationIgnored private var loading: Set<URL> = []

    private static let spotify = "com.spotify.client"

    init() {
        // Songs changed from anywhere else, noted with the cards closed too, so the songs before are there on opening.
        DistributedNotificationCenter.default().addObserver(forName: .init("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main) { [weak self] note in
            // "Stopped" also comes as Spotify quits, and talking to it then would launch it again.
            guard let self else { return }
            let player = note.userInfo?["Player State"] as? String
            sounding = player == "Playing"
            guard player != "Stopped", Date() > quiet else { return }
            if allowed { refresh(after: 0.2) } else if open { authorize() }
        }
    }

    func toggle() {
        if open { close(); return }
        open = true
        seeded = false
        show()
        tries = 0
        if running { connect() } else { launch() }
    }

    var running: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: Music.spotify).isEmpty }

    private func connect() {
        problem = allowed ? nil : "Connecting to Spotify…"
        asking?.terminate()   // opening again is a fresh try, not another wait on the old one
        asking = nil
        authorize()
    }

    /// Opens Spotify behind whatever is in front, without showing its window.
    private func launch() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Music.spotify) else { problem = "Spotify is not installed"; return }
        problem = "Opening Spotify…"
        let quietly = NSWorkspace.OpenConfiguration()
        quietly.activates = false
        quietly.hides = true
        quietly.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: url, configuration: quietly) { [weak self] app, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {   // it takes a moment before it answers
                guard let self, self.open else { return }
                guard app != nil else { self.problem = "Couldn’t open Spotify"; return }
                self.tries = 5
                self.queued = "play"   // opening it from the pad means "play something"
                self.connect()
            }
        }
    }

    /// Play, pause and skip for Spotify itself while it runs: the media keys go to whatever played last.
    /// False: leave it to them. Never waits for a permission question, which would stall the trackpad.
    func control(_ action: ActionSpec) -> Bool {
        guard running else { return false }
        let command = switch action {
        case .next: "next track"
        case .previous: "set player position to 0\nprevious track"   // "previous track" alone restarts the song
        default: "playpause"
        }
        guard allowed else {
            if !denied { queued = command }
            authorize()
            return !denied
        }
        if !open || problem != nil { tell(command) }
        else if action == .next { step(1) }
        else if action == .previous { step(-1) }
        else { playPause() }
        return true
    }

    /// macOS asks the first time and waits for the answer. Asked from a child process, which counts as MacPad:
    /// the call that only asks (AEDeterminePermissionToAutomateTarget) can stay unanswered for good.
    private func authorize() {
        guard asking == nil else { return }
        let child = Process(), errors = Pipe()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        child.arguments = ["-e", "tell application id \"\(Music.spotify)\" to get player state"]
        child.standardOutput = FileHandle.nullDevice
        child.standardError = errors
        child.terminationHandler = { [weak self] child in
            let text = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            DispatchQueue.main.async {
                guard let self, self.asking === child else { return }   // replaced by a newer try
                self.asking = nil
                self.problem = Music.verdict(status: child.terminationStatus, errors: text)
                self.allowed = self.problem == nil
                self.denied = self.problem == Music.allowHint
                if self.allowed, let command = self.queued { self.tell(command) }
                self.queued = nil
                if self.allowed { self.refresh(after: 0) } else { diag("spotify permission: \(child.terminationStatus) \(text)") }
            }
        }
        do { try child.run() } catch { problem = "Could not reach Spotify"; return }
        asking = child
        // Still waiting: say where the switch is, but leave time to answer the question macOS may be showing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.asking === child { self?.problem = Music.allowHint }
        }
        // Never answered: give up, so that opening the cards again asks again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { if child.isRunning { child.terminate() } }
    }

    private static let allowHint = "Allow MacPad to control Spotify under System Settings › Privacy & Security › Automation"

    /// What to show after asking Spotify for its state, or nil when it answered. -1743 is macOS saying no.
    static func verdict(status: Int32, errors: String) -> String? {
        if status == 0 { return nil }
        return errors.contains("-1743") ? allowHint : "Spotify did not answer. Close the cards and open them to try again."
    }

    func close() {
        guard open else { return }
        open = false
        pending?.cancel()
        card.hide()
    }

    func contains(_ p: NSPoint) -> Bool { card.contains(p) }

    /// Out of the way for a screenshot, and back.
    func setHidden(_ hidden: Bool) {
        guard open else { return }
        hidden ? card.hide() : show()
    }

    /// One song on (1) or back (-1).
    func step(_ d: Int) {
        guard open, problem == nil else { return }
        // "previous track" alone restarts a song that is under way.
        tell(d > 0 ? "next track" : "set player position to 0\nprevious track")
        // A song we know slides in at once and is confirmed after the last step of a run; an unknown one is read right away.
        let known = reel[d] != nil
        skip = (d, known)
        withAnimation(.snappy) { reel.step(d) }
        loadCovers()
        quiet = Date().addingTimeInterval(known ? 0.8 : 0)
        refresh(after: known ? 0.8 : 0.3)
    }

    func playPause() {
        guard open, problem == nil else { return }
        tell("playpause")
        playing.toggle()
        refresh(after: 0.8)
    }

    @discardableResult private func tell(_ command: String) -> NSAppleEventDescriptor? {
        // A bare "tell" would launch a Spotify that was quit.
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Music.spotify).isEmpty else { problem = "Open Spotify first"; return nil }
        return NSAppleScript(source: "with timeout of 1 seconds\ntell application \"Spotify\"\n\(command)\nend tell\nend timeout")?.executeAndReturnError(nil)
    }

    private func refresh(after delay: Double) {
        guard allowed else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.read() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func read() {
        guard let d = tell("set t to current track\nreturn {id of t, name of t, artist of t, artwork url of t, player state is playing}"),
              d.numberOfItems == 5, let id = d.atIndex(1)?.stringValue else {
            if tries > 0 { tries -= 1; refresh(after: 1) }
            else if problem == nil { problem = "Nothing is playing in Spotify" }
            return
        }
        problem = nil
        playing = d.atIndex(5)?.booleanValue ?? false
        let track = Track(id: id, title: d.atIndex(2)?.stringValue ?? "", artist: d.atIndex(3)?.stringValue ?? "",
                          art: d.atIndex(4)?.stringValue.flatMap(URL.init(string:)))
        withAnimation(.snappy) { reel.move(to: track, skipped: skip.way, guessed: skip.guessed) }
        skip = (0, false)
        guard open else { return }
        loadCovers()
        Task { @MainActor in
            guard SpotifyWeb.shared.connected else { return }
            do {
                if !seeded { seeded = true; reel.seed(try await SpotifyWeb.shared.recent()) }
                let queue = try await SpotifyWeb.shared.queue(current: track)
                // Spotify moved on while we asked: the queue belongs to another song.
                if let queue, reel.current?.id == track.id { reel.next = queue }
                loadCovers()
            } catch { diag("spotify web: \(error)") }
        }
    }

    private func loadCovers() {
        for url in (-3...4).compactMap({ reel[$0]?.art }) where covers[url] == nil && !loading.contains(url) {
            loading.insert(url)
            Task { @MainActor in
                if let data = try? await URLSession.shared.data(from: url).0 { covers[url] = NSImage(data: data) }
                loading.remove(url)
            }
        }
    }

    private func show() { card.show { MusicView(music: self) } }
}

struct MusicView: View {
    var music: Music

    var body: some View {
        VStack(spacing: 15) {
            pill
            ZStack {
                // Keyed by place in the run of songs, so cards slide across instead of swapping pictures.
                ForEach((-2...2).map { music.reel.position + $0 }, id: \.self) { key in
                    card(key - music.reel.position)
                }
            }
            .frame(width: 416, height: 154)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var pill: some View {
        HStack(spacing: 12) {
            if let problem = music.problem {
                Text(problem).multilineTextAlignment(.center)
            } else if let t = music.reel.current {
                (Text(t.title) + Text("  .  \(t.artist)").foregroundColor(Color(white: 0.48))).lineLimit(1)
                Button { music.playPause() } label: { Image(systemName: music.playing ? "pause.fill" : "play.fill").frame(width: 20, height: 20) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(music.playing ? "Pause" : "Play")
            }
        }
        .font(.system(size: 16))
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.black, in: Capsule())
        .frame(maxWidth: 416)
    }

    private func card(_ offset: Int) -> some View {
        let side = Double(offset.signum()), far = Double(abs(offset))
        // No cover: a tint of its own, golden-ratio spaced by place in the run so neighbours differ and it slides with the card.
        var hue = (Double(music.reel.position + offset) * 0.618).truncatingRemainder(dividingBy: 1)
        if hue < 0 { hue += 1 }
        return ZStack {
            if let url = music.reel[offset]?.art, let image = music.covers[url] {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                // Muted, two near hues and no icon: reads as a cover, not a gap.
                LinearGradient(colors: [Color(hue: hue, saturation: 0.25, brightness: 0.48),
                                        Color(hue: (hue + 0.09).truncatingRemainder(dividingBy: 1), saturation: 0.35, brightness: 0.2)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .frame(width: 154, height: 154)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .brightness(-0.08 * far)
        .rotation3DEffect(.degrees(-62 * side), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
        .scaleEffect(offset == 0 ? 1 : 0.92 - 0.05 * far)
        .offset(x: offset == 0 ? 0 : side * (68 + 37 * far))
        .zIndex(-far)
    }
}
