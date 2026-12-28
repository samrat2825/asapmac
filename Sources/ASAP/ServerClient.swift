import Foundation

enum ServerClient {
    static func read(_ profile: ServerProfile, token: String = "") async throws -> ServerReading {
        try profile.validate(token: token)
        switch profile.source {
        case .ssh: return try await ssh(profile)
        case .prometheus: return try await prometheus(profile, token: token)
        }
    }

    // Fixed, read-only Linux commands. No user input is interpolated into the remote shell.
    private static let script = """
    export LC_ALL=C
    printf 'CPU1 '; head -n 1 /proc/stat
    sleep 1
    printf 'CPU2 '; head -n 1 /proc/stat
    awk '/^MemTotal:|^MemAvailable:/ { print $1, $2 }' /proc/meminfo
    printf 'CORES '; grep -c '^cpu[0-9]' /proc/stat
    printf 'DISK '; df -Pk / | tail -n 1
    """

    static func sshArguments(_ p: ServerProfile) -> [String] {
        var args = ["-T", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
                    "-o", "ConnectTimeout=5", "-o", "ServerAliveInterval=5",
                    "-o", "ServerAliveCountMax=1", "-o", "ClearAllForwardings=yes",
                    "-o", "ForwardAgent=no", "-o", "PermitLocalCommand=no", "-o", "LogLevel=ERROR"]
        if p.port != 0 { args += ["-p", String(p.port)] }
        return args + ["--", p.destination, script]
    }

    private final class SSHRun: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var cancelled = false

        func launch(_ process: Process) throws {
            lock.lock()
            defer { lock.unlock() }
            if cancelled { throw CancellationError() }
            try process.run()
            self.process = process
        }

        func cancel() {
            lock.lock()
            defer { lock.unlock() }
            cancelled = true
            if let process, process.isRunning { process.terminate() }
        }

        var wasStopped: Bool {
            lock.lock()
            defer { lock.unlock() }
            return cancelled
        }

        func finish() {
            lock.lock()
            process = nil
            lock.unlock()
        }
    }

    private static func ssh(_ profile: ServerProfile) async throws -> ServerReading {
        let arguments = sshArguments(profile)
        let run = SSHRun()
        let output: String = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
                DispatchQueue.global(qos: .utility).async {
                    let process = Process()
                    let pipe = Pipe()
                    let errors = Pipe()
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
                    process.arguments = arguments
                    process.standardInput = FileHandle.nullDevice
                    process.standardOutput = pipe
                    process.standardError = errors
                    do { try run.launch(process) } catch {
                        continuation.resume(throwing: error); return
                    }
                    // A stalled connection cannot keep the monitor busy indefinitely.
                    let deadline = DispatchWorkItem { run.cancel() }
                    DispatchQueue.global().asyncAfter(deadline: .now() + 12, execute: deadline)
                    var data = Data()
                    while let chunk = try? pipe.fileHandleForReading.read(upToCount: 4096), !chunk.isEmpty {
                        data.append(chunk)
                        if data.count > 65536 { run.cancel(); break }
                    }
                    pipe.fileHandleForReading.closeFile()
                    process.waitUntilExit()
                    deadline.cancel()
                    run.finish()
                    guard process.terminationStatus == 0, data.count <= 65536 else {
                        // Not after a timeout: a proxy child may still hold the pipe open.
                        let failure = run.wasStopped ? .timedOut
                            : SSHFailure(stderr: String(decoding: errors.fileHandleForReading.availableData, as: UTF8.self))
                        continuation.resume(throwing: ServerError.ssh(failure))
                        return
                    }
                    continuation.resume(returning: String(decoding: data, as: UTF8.self))
                }
            }
        } onCancel: { run.cancel() }
        try Task.checkCancellation()
        return try parseSSH(output)
    }

    static func parseSSH(_ text: String) throws -> ServerReading {
        let lines = text.components(separatedBy: .newlines)
        func fields(_ label: String) -> [Substring] {
            lines.first { $0.hasPrefix(label) }?.split(whereSeparator: \.isWhitespace) ?? []
        }
        func counters(_ label: String) -> (total: Double, idle: Double)? {
            let f = fields(label)
            guard f.count >= 10, f[1] == "cpu" else { return nil }
            let v = f[2..<10].compactMap { Double($0) }
            guard v.count == 8, v.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return nil }
            return (v.reduce(0, +), v[3] + v[4])
        }
        let disk = fields("DISK ")
        guard let a = counters("CPU1 "), let b = counters("CPU2 "), b.total > a.total,
              b.idle >= a.idle, b.idle - a.idle <= b.total - a.total,
              let total = fields("MemTotal:").dropFirst().first.flatMap({ Double($0) }),
              let available = fields("MemAvailable:").dropFirst().first.flatMap({ Double($0) }),
              disk.count >= 7, let diskTotal = Double(disk[2]), let diskUsed = Double(disk[3]),
              available >= 0, available <= total else {
            throw ServerError.message("Expected Linux /proc and root filesystem metrics.")
        }
        return try ServerReading(cpu: 100 * (1 - (b.idle - a.idle) / (b.total - a.total)),
                                 memoryUsed: (total - available) * 1024, memoryTotal: total * 1024,
                                 diskUsed: diskUsed * 1024, diskTotal: diskTotal * 1024,
                                 cores: fields("CORES ").dropFirst().first.flatMap { Int($0) })
    }

    // PromQL strings are quoted independently of URL encoding. Never splice raw label text.
    static func quotedLabel(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    static func selector(_ p: ServerProfile) -> String {
        "instance=" + quotedLabel(p.instance) + (p.job.isEmpty ? "" : ",job=" + quotedLabel(p.job))
    }

    static func queryURL(_ profile: ServerProfile, _ query: String) throws -> URL {
        guard let base = URL(string: profile.endpoint),
              var parts = URLComponents(url: base.appendingPathComponent("api").appendingPathComponent("v1").appendingPathComponent("query"), resolvingAgainstBaseURL: false) else {
            throw ServerError.message("Invalid Prometheus URL.")
        }
        parts.queryItems = [URLQueryItem(name: "query", value: query)]
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = parts.url else { throw ServerError.message("Invalid Prometheus query URL.") }
        return url
    }

    private struct Response: Decodable {
        let status: String
        let data: ResultData?
        struct ResultData: Decodable { let resultType: String; let result: [Sample] }
        struct Sample: Decodable {
            let number: Double?
            enum CodingKeys: String, CodingKey { case value }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                var v = try c.nestedUnkeyedContainer(forKey: .value)
                _ = try v.decode(Double.self)
                number = Double(try v.decode(String.self))
            }
        }
    }

    static func parsePrometheus(_ data: Data) throws -> Double {
        let r = try JSONDecoder().decode(Response.self, from: data)
        guard r.status == "success", let d = r.data, d.resultType == "vector",
              d.result.count == 1, let n = d.result.first?.number, n.isFinite, n >= 0 else {
            throw ServerError.message("Expected one valid result. Check instance, job and node exporter metrics.")
        }
        return n
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)   // never forward credentials to an unexpected endpoint
        }
    }

    private static func prometheus(_ profile: ServerProfile, token: String) async throws -> ServerReading {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let labels = selector(profile)
        let disk = labels + ",mountpoint=" + quotedLabel(profile.mount)
        func query(_ expression: String) async throws -> Double {
            var request = URLRequest(url: try queryURL(profile, expression))
            if !token.isEmpty { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), data.count <= 65536 else {
                throw ServerError.message("Prometheus request failed. Check the URL, permissions and token.")
            }
            return try parsePrometheus(data)
        }
        // Filter to exactly one live scrape target before attributing aggregated CPU to it.
        guard try await query("up{\(labels)}") == 1 else { throw ServerError.message("Prometheus target is down.") }
        async let cpu = query("100 * (1 - avg(rate(node_cpu_seconds_total{\(labels),mode=\"idle\"}[2m])))")
        async let memory = query("node_memory_MemTotal_bytes{\(labels)}")
        async let available = query("node_memory_MemAvailable_bytes{\(labels)}")
        async let size = query("node_filesystem_size_bytes{\(disk)}")
        async let free = query("node_filesystem_free_bytes{\(disk)}")
        async let cores = query("count(node_cpu_seconds_total{\(labels),mode=\"idle\"})")
        let (c, m, a, s, f) = try await (cpu, memory, available, size, free)
        return try ServerReading(cpu: c, memoryUsed: m - a, memoryTotal: m, diskUsed: s - f, diskTotal: s,
                                 cores: (try? await cores).flatMap { Int(exactly: $0) })   // without it the row still shows
    }
}
