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

    var title: String { name.isEmpty ? (source == .ssh ? destination : instance) : name }

    func validate(token: String = "") throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ServerError.message("Enter a server name.") }
        guard [5, 15, 30, 60].contains(interval) else { throw ServerError.message("Choose a refresh interval.") }
        switch source {
        case .ssh:
            guard destination.range(of: #"^[A-Za-z0-9_\[][A-Za-z0-9_.:@%\[\]-]*$"#, options: .regularExpression) != nil,
                  !destination.contains("\n"), port >= 0, port <= 65535 else {
                throw ServerError.message("Enter an SSH alias or user@host and a valid port (0 uses SSH config).")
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
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

struct ServerReading: Equatable {
    let cpu: Double
    let memoryUsed: Double
    let memoryTotal: Double
    let diskUsed: Double
    let diskTotal: Double

    var memoryPercent: Double { memoryUsed / memoryTotal * 100 }
    var diskPercent: Double { diskUsed / diskTotal * 100 }

    init(cpu: Double, memoryUsed: Double, memoryTotal: Double, diskUsed: Double, diskTotal: Double) throws {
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
