import Foundation
import Security

enum ServerSource: String, Codable, CaseIterable {
    case ssh, prometheus
    var title: String { self == .ssh ? "SSH" : "Prometheus API" }
}

struct ServerProfile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var source = ServerSource.ssh
    var destination = ""    // SSH config alias or user@host
    var port = 0             // zero uses the user's SSH configuration
    var endpoint = ""       // Prometheus base URL, optionally with a path prefix
    var instance = ""       // node exporter's instance label
    var job = ""            // optional job label to distinguish exporters
    var mount = "/"
    var interval = 15

    var title: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? (source == .ssh ? address : instance) : typed
    }

    /// The host names in an ~/.ssh/config, in the order written. Patterns such as `*` are not servers.
    // shortcut: `Include`d files are not followed; those hosts can still be typed by hand.
    static func sshAliases(_ config: String) -> [String] {
        var seen = Set<String>()
        return config.split(whereSeparator: \.isNewline).flatMap { line -> [String] in
            let words = line.split { $0 == " " || $0 == "\t" || $0 == "=" }.map(String.init)
            guard words.first?.lowercased() == "host" else { return [] }
            return words.dropFirst().prefix { !$0.hasPrefix("#") }
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
        }
        .filter { $0.range(of: #"^[A-Za-z0-9_][A-Za-z0-9_.-]*$"#, options: .regularExpression) != nil && seen.insert($0).inserted }
    }

    // The form shows `destination` as two fields; only `destination` is stored.
    var address: String {
        get { destination.lastIndex(of: "@").map { String(destination[destination.index(after: $0)...]) } ?? destination }
        set { destination = newValue.contains("@") || user.isEmpty ? newValue : user + "@" + newValue }
    }
    var user: String {
        get { destination.lastIndex(of: "@").map { String(destination[..<$0]) } ?? "" }
        set { destination = newValue.isEmpty ? address : newValue + "@" + address }
    }

    /// What to run once in Terminal to accept the host key and check the login.
    var terminalCommand: String { "ssh " + (port == 0 ? "" : "-p \(port) ") + "'\(destination)'" }

    /// An ~/.ssh/config entry, for servers that need a key file.
    var configEntry: String {
        """
        Host my-server
          HostName \(address.isEmpty ? "SERVER_ADDRESS" : address)
          User \(user.isEmpty ? "ubuntu" : user)
          IdentityFile ~/.ssh/YOUR_KEY.pem
        """ + (port == 0 ? "" : "\n  Port \(port)")
    }

    func validate(token: String = "") throws {
        guard [5, 15, 30, 60].contains(interval) else { throw ServerError.message("Choose a refresh interval.") }
        switch source {
        case .ssh:
            guard !address.isEmpty else { throw ServerError.message("Choose an SSH host or enter the server address.") }
            guard destination.range(of: #"^[A-Za-z0-9_\[][A-Za-z0-9_.:@%\[\]-]*$"#, options: .regularExpression) != nil,
                  !destination.contains("\n"), !destination.hasSuffix("@"), port >= 0, port <= 65535 else {
                throw ServerError.message("Check the address, username and port. Spaces and other symbols aren't allowed.")
            }
        case .prometheus:
            guard let target = URLComponents(string: endpoint),
                  ["http", "https"].contains(target.scheme?.lowercased() ?? ""),
                  target.host?.isEmpty == false, target.user == nil, target.password == nil,
                  target.query == nil, target.fragment == nil, target.url != nil else {
                throw ServerError.message("Enter a Prometheus base URL without credentials, query or fragment.")
            }
            if !token.isEmpty && target.scheme?.lowercased() != "https" {
                throw ServerError.message("Bearer tokens require HTTPS.")
            }
            guard !token.contains(where: \.isNewline), !instance.isEmpty, !mount.isEmpty,
                  ![instance, job, mount].contains(where: { $0.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) }) else {
                throw ServerError.message("Enter an instance label and filesystem mount point.")
            }
        }
    }
}

enum ServerError: LocalizedError {
    case message(String)
    case ssh(SSHFailure)
    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        case .ssh(let failure): return failure.title   // short: it also has to fit the notch card
        }
    }
}

/// Why `ssh` gave up, worked out from what it printed.
enum SSHFailure: Equatable {
    case changedKey, unknownKey, denied, unresolved, refused, timedOut
    case other(String)

    init(stderr: String) {
        // Changed is checked first: it also ends in "Host key verification failed".
        if stderr.contains("REMOTE HOST IDENTIFICATION HAS CHANGED") { self = .changedKey }
        else if stderr.contains("Host key verification failed") { self = .unknownKey }
        else if stderr.contains("Permission denied") { self = .denied }
        else if stderr.contains("Could not resolve hostname") { self = .unresolved }
        else if stderr.contains("Connection refused") { self = .refused }
        else if stderr.contains("timed out") { self = .timedOut }
        else { self = .other(stderr.split(whereSeparator: \.isNewline).last.map(String.init) ?? "") }
    }

    var title: String {
        switch self {
        case .changedKey: "Server identity has changed"
        case .unknownKey: "Server not trusted yet"
        case .denied: "Login refused"
        case .unresolved: "Address not found"
        case .refused: "Connection refused"
        case .timedOut: "Server didn't respond"
        case .other: "SSH failed"
        }
    }

    var fix: String {
        switch self {
        case .changedKey: "The server's host key differs from the one your Mac saved. This is expected if you rebuilt the server; otherwise someone could be intercepting the connection. Once you're sure, remove the old key with ssh-keygen -R followed by the address, then connect again in Terminal."
        case .unknownKey: "Run this command once in Terminal, type yes when asked, then test again."
        case .denied: "Check the username (often ubuntu, ec2-user or root). Passwords don't work here, only SSH keys. If you have a .pem key file, move it to ~/.ssh, run chmod 400 on it, add the entry below to ~/.ssh/config, then use my-server as the address and clear the username and port."
        case .unresolved: "Check the address for typos. If it's an alias, it must be listed in ~/.ssh/config."
        case .refused: "The server answered but nothing is listening for SSH. Check the port and that SSH is running."
        case .timedOut: "Check the address, that the server is on, and that its firewall or cloud security group allows SSH from your network."
        case .other(let line): line.isEmpty ? "Try the command below in Terminal to see what happens." : line
        }
    }
}

struct ServerReading: Equatable {
    let cpu: Double
    let memoryUsed: Double
    let memoryTotal: Double
    let diskUsed: Double
    let diskTotal: Double
    let cores: Int?

    var memoryPercent: Double { memoryUsed / memoryTotal * 100 }
    var diskPercent: Double { diskUsed / diskTotal * 100 }

    init(cpu: Double, memoryUsed: Double, memoryTotal: Double, diskUsed: Double, diskTotal: Double, cores: Int? = nil) throws {
        guard [cpu, memoryUsed, memoryTotal, diskUsed, diskTotal].allSatisfy(\.isFinite),
              (0...100).contains(cpu), memoryTotal > 0, diskTotal > 0,
              memoryUsed >= 0, memoryUsed <= memoryTotal, diskUsed >= 0, diskUsed <= diskTotal else {
            throw ServerError.message("Invalid or incomplete server metrics.")
        }
        self.cpu = cpu
        self.memoryUsed = memoryUsed
        self.memoryTotal = memoryTotal
        self.diskUsed = diskUsed
        self.diskTotal = diskTotal
        self.cores = cores.flatMap { $0 > 0 ? $0 : nil }
    }
}

/// Only connection details are saved in preferences. API credentials stay in the user's Keychain.
enum ServerSecrets {
    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "MacPad.ServerMonitor",
         kSecAttrAccount as String: id.uuidString]
    }

    static func read(_ id: UUID) throws -> String {
        var q = query(id)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = item as? Data,
              let text = String(data: data, encoding: .utf8) else {
            throw ServerError.message("Could not read the API token from Keychain.")
        }
        return text
    }

    static func write(_ token: String, for id: UUID) throws {
        let q = query(id)
        if token.isEmpty {
            let status = SecItemDelete(q as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw ServerError.message("Could not remove the API token from Keychain.")
            }
            return
        }
        let data = Data(token.utf8)
        var status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            status = SecItemAdd(add as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ServerError.message("Could not save the API token in Keychain.") }
    }
}
