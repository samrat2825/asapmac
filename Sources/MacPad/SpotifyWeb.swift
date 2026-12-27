import AuthenticationServices
import CryptoKit

/// Not offered in Settings for now, so nothing signs in; the music cards work without it.
/// Read-only Spotify Web API: the queue and what played before. Sign-in is PKCE with the user's own Client ID,
/// as Spotify allows a personal app only a handful of users. The refresh token lives in the Keychain.
@MainActor @Observable final class SpotifyWeb: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = SpotifyWeb()
    static let redirect = "macpad://callback"

    var clientID = UserDefaults.standard.string(forKey: "spotify.clientID") ?? "" {
        didSet { UserDefaults.standard.set(clientID, forKey: "spotify.clientID") }
    }
    private(set) var connected = SpotifyWeb.keychain() != nil
    private(set) var error: String?
    @ObservationIgnored private var access: (token: String, expires: Date)?
    @ObservationIgnored private var renewing: Task<String, Error>?
    @ObservationIgnored private var session: ASWebAuthenticationSession?

    func connect() {
        error = nil
        let verifier = Self.base64URL(Data((0..<64).map { _ in UInt8.random(in: .min ... .max) }))
        let state = UUID().uuidString
        var url = URLComponents(string: "https://accounts.spotify.com/authorize")!
        url.queryItems = ["client_id": clientID.trimmingCharacters(in: .whitespaces), "response_type": "code", "redirect_uri": Self.redirect,
                          "scope": "user-read-playback-state user-read-currently-playing user-read-recently-played", "state": state,
                          "code_challenge_method": "S256", "code_challenge": Self.challenge(verifier)].map(URLQueryItem.init)
        let session = ASWebAuthenticationSession(url: url.url!, callbackURLScheme: "macpad") { [weak self] callback, _ in
            Task { @MainActor in
                let items = callback.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
                let value = { (name: String) in items.first { $0.name == name }?.value }
                guard let self, value("state") == state, let code = value("code") else { self?.error = "Spotify sign-in did not finish"; return }
                do {
                    _ = try await self.token(["grant_type": "authorization_code", "code": code, "redirect_uri": Self.redirect, "code_verifier": verifier])
                } catch { self.error = "Spotify refused the sign-in. Check the Client ID and redirect URI." }
            }
        }
        session.presentationContextProvider = self
        session.start()
        self.session = session
    }

    func disconnect() {
        Self.keychain(set: nil)
        access = nil
        connected = false
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { NSApp.keyWindow ?? ASPresentationAnchor() }
    }

    /// Songs played before, oldest first.
    func recent() async throws -> [Track] {
        let r: Recent = try await get("me/player/recently-played?limit=20")
        return r.items.reversed().map(\.track.track)
    }

    /// The coming songs, or nil if Spotify reports another song than `current`.
    func queue(current: Track) async throws -> [Track]? {
        let q: Queue = try await get("me/player/queue")
        guard let playing = q.currentlyPlaying, playing.uri == current.id || playing.name == current.title else { return nil }
        return q.queue.map(\.track)
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/\(path)")!)
        request.setValue("Bearer \(try await bearer())", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try Self.decoder.decode(T.self, from: data)
    }

    private func bearer() async throws -> String {
        if let access, access.expires > Date() { return access.token }
        // One renewal at a time: Spotify may replace the refresh token with each use.
        if let renewing { return try await renewing.value }
        guard let refresh = Self.keychain() else { throw URLError(.userAuthenticationRequired) }
        let task = Task { try await token(["grant_type": "refresh_token", "refresh_token": refresh]) }
        renewing = task
        defer { renewing = nil }
        return try await task.value
    }

    private func token(_ fields: [String: String]) async throws -> String {
        var body = URLComponents()
        body.queryItems = fields.merging(["client_id": clientID.trimmingCharacters(in: .whitespaces)]) { a, _ in a }.map(URLQueryItem.init)
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data((body.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        // A revoked or expired grant: ask the user to connect again.
        if status == 400, fields["grant_type"] == "refresh_token" { disconnect() }
        guard status == 200 else { throw URLError(.userAuthenticationRequired) }
        let t = try Self.decoder.decode(Token.self, from: data)
        if let refresh = t.refreshToken { Self.keychain(set: refresh) }
        access = (t.accessToken, Date().addingTimeInterval(t.expiresIn - 60))
        connected = true
        return t.accessToken
    }

    nonisolated static func challenge(_ verifier: String) -> String { base64URL(Data(SHA256.hash(data: Data(verifier.utf8)))) }

    private nonisolated static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static var keychainQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.macpad.spotify", kSecAttrAccount as String: "refresh"]
    }

    private static func keychain() -> String? {
        var out: CFTypeRef?
        SecItemCopyMatching(keychainQuery.merging([kSecReturnData as String: true]) { a, _ in a } as CFDictionary, &out)
        return (out as? Data).flatMap { String(data: $0, encoding: .utf8) }
    }

    private static func keychain(set value: String?) {
        SecItemDelete(keychainQuery as CFDictionary)
        if let value { SecItemAdd(keychainQuery.merging([kSecValueData as String: Data(value.utf8)]) { a, _ in a } as CFDictionary, nil) }
    }

    nonisolated static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }

    private struct Token: Decodable { let accessToken: String; let expiresIn: Double; let refreshToken: String? }
    private struct Recent: Decodable { struct Item: Decodable { let track: Item_ }; let items: [Item] }
    struct Queue: Decodable { let currentlyPlaying: Item_?; let queue: [Item_] }

    /// A song or a podcast episode: an episode has its pictures on itself, not on an album.
    struct Item_: Decodable {
        struct Named: Decodable { let name: String }
        struct Image: Decodable { let url: URL }
        struct Album: Decodable { let images: [Image]? }
        let uri: String
        let name: String
        let artists: [Named]?
        let album: Album?
        let images: [Image]?

        var track: Track {
            Track(id: uri, title: name, artist: artists?.map(\.name).joined(separator: ", ") ?? "", art: (album?.images ?? images)?.first?.url)
        }
    }
}
