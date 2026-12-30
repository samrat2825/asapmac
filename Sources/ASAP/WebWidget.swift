import Foundation

/// A widget made in Settings: one web request and which of the numbers in its answer to show.
/// Nothing here goes through a shell, so a pasted command can only ever ask a web address for data.
struct WebRequest: Codable, Equatable {
    var method = "GET"
    var url = ""
    var headers = ""     // one "Name: value" per line
    var body = ""

    struct Problem: Error, Equatable { let message: String; init(_ message: String) { self.message = message } }

    /// A plain link, or a curl command as API docs and browsers give it.
    static func parse(_ text: String) throws -> WebRequest {
        var words = try split(text)
        if words.first == "$" { words.removeFirst() }
        guard words.first == "curl" else {
            guard words.count == 1 else { throw Problem("Paste a link, or a command that starts with curl.") }
            return WebRequest(url: words[0].contains("://") ? words[0] : "https://" + words[0])
        }
        var r = WebRequest(), headers: [String] = [], data: [String] = [], urls: [String] = [], method: String?, asQuery = false
        var rest = Array(words.dropFirst())
        let takesValue: Set = ["H", "X", "d", "u", "b", "A", "e", "o", "m", "w", "F", "T",
                               "header", "request", "data", "data-raw", "data-binary", "data-ascii", "data-urlencode", "json", "user", "cookie",
                               "user-agent", "referer", "url", "output", "max-time", "connect-timeout", "retry", "write-out", "form", "upload-file"]
        let harmless: Set = ["s", "S", "L", "k", "v", "i", "f", "g", "#", "silent", "show-error", "location", "insecure", "verbose", "include", "fail",
                             "globoff", "compressed", "no-progress-meter", "fail-with-body", "http1.1", "http2"]
        while !rest.isEmpty {
            let word = rest.removeFirst()
            guard word.hasPrefix("-"), word.count > 1 else { urls.append(word); continue }
            var flag: String, value: String?
            if word.hasPrefix("--") {
                flag = String(word.dropFirst(2))
            } else {   // -sSL, and -XPOST with its value stuck on
                var letters = String(word.dropFirst())
                while letters.count > 1, harmless.contains(String(letters.first!)) { letters.removeFirst() }
                flag = String(letters.first!)
                if letters.count > 1 { value = String(letters.dropFirst()) }
            }
            if harmless.contains(flag) { continue }
            if flag == "G" || flag == "get" { asQuery = true; continue }
            if flag == "I" || flag == "head" { throw Problem("This command only asks for headers, so there is no data to show.") }
            guard takesValue.contains(flag) else { throw Problem("ASAP doesn’t understand “\(word)”. Remove it, or fill in the details below.") }
            if value == nil { guard !rest.isEmpty else { throw Problem("“\(word)” is missing what comes after it.") }; value = rest.removeFirst() }
            let v = value!
            switch flag {
            case "H", "header": headers.append(v)
            case "X", "request": method = v.uppercased()
            case "d", "data", "data-ascii", "data-binary", "data-raw", "data-urlencode", "json":
                if v.hasPrefix("@") && flag != "data-raw" { throw Problem("ASAP can’t read a file into a request. Paste the text itself instead.") }
                data.append(flag == "data-urlencode" ? encode(v) : v)
                if flag == "json" { headers += ["Content-Type: application/json", "Accept: application/json"] }
            case "u", "user": headers.append("Authorization: Basic " + Data(v.utf8).base64EncodedString())
            case "b", "cookie": headers.append("Cookie: " + v)
            case "A", "user-agent": headers.append("User-Agent: " + v)
            case "e", "referer": headers.append("Referer: " + v)
            case "url": urls.append(v)
            case "F", "form", "T", "upload-file": throw Problem("Commands that upload files aren’t supported.")
            default: break   // output and timing options don't apply
            }
        }
        guard urls.count == 1 else { throw Problem(urls.isEmpty ? "There is no link in this command." : "This command has more than one link. Keep one.") }
        r.url = urls[0].contains("://") ? urls[0] : "https://" + urls[0]
        let joined = data.joined(separator: "&")
        if asQuery { if !joined.isEmpty { r.url += (r.url.contains("?") ? "&" : "?") + joined } }
        else { r.body = joined }
        r.method = method ?? (r.body.isEmpty ? "GET" : "POST")
        // The system sets these itself, and a pasted Accept-Encoding would leave the answer unreadable.
        r.headers = headers.filter { !["accept-encoding", "host", "content-length", "connection"].contains($0.prefix { $0 != ":" }.lowercased()) }.joined(separator: "\n")
        return r
    }

    private static func encode(_ pair: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let value = parts.last!.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return parts.count == 2 && !parts[0].isEmpty ? parts[0] + "=" + value : value
    }

    /// Words as a shell would see them, refusing whatever would need a shell to work out.
    private static func split(_ text: String) throws -> [String] {
        let needsShell = Problem("This command relies on Terminal to fill something in ($, |, ; or >). Replace it with the real value.")
        // Text fields like to curl straight quotes.
        let text = text.replacingOccurrences(of: "“", with: "\"").replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "‘", with: "'").replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "\r\n", with: "\n")
        var words: [String] = [], word = "", started = false, quote: Character?, ansi = false
        var i = text.startIndex
        func next() -> Character? {
            let j = text.index(after: i)
            return j < text.endIndex ? text[j] : nil
        }
        while i < text.endIndex {
            let c = text[i]
            if let q = quote {
                if c == q { quote = nil; ansi = false }
                else if c == "\\" && (q == "\"" || ansi), let n = next() {
                    i = text.index(after: i)
                    if ansi { word.append(["n": "\n", "t": "\t", "r": "\r"][n] ?? n) }
                    else if n == "\"" || n == "\\" || n == "$" || n == "`" { word.append(n) }
                    else if n != "\n" { word.append("\\"); word.append(n) }
                } else if q == "\"" && (c == "`" || (c == "$" && next().map { $0 == "(" || $0 == "{" || $0.isLetter } == true)) { throw needsShell }
                else { word.append(c) }
            } else if c == "'" || c == "\"" { quote = c; started = true }
            else if c == "$" && next() == "'" { i = text.index(after: i); quote = "'"; ansi = true; started = true }
            else if c == "\\", let n = next() {
                i = text.index(after: i)
                if n != "\n" { word.append(n); started = true }
            } else if c.isWhitespace {
                if started || !word.isEmpty { words.append(word); word = ""; started = false }
            } else if "|;<>`".contains(c) || (c == "$" && next().map { $0 == "(" || $0 == "{" || $0.isLetter } == true)
                        || (c == "&" && (next().map { $0.isWhitespace || $0 == "&" } ?? true)) { throw needsShell }
            else { word.append(c) }
            i = text.index(after: i)
        }
        guard quote == nil else { throw Problem("A quote is opened but never closed. Copy the whole command again.") }
        if started || !word.isEmpty { words.append(word) }
        guard !words.isEmpty else { throw Problem("Paste a link or a curl command first.") }
        return words
    }

    func urlRequest() throws -> URLRequest {
        guard let url = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil
        else { throw Problem("That doesn’t look like a web address.") }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = method
        if !body.isEmpty { r.httpBody = Data(body.utf8); r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type") }
        for line in headers.split(whereSeparator: \.isNewline) {
            guard let colon = line.firstIndex(of: ":") else { throw Problem("Each header needs a name, a colon and a value.") }
            r.setValue(line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces), forHTTPHeaderField: line[..<colon].trimmingCharacters(in: .whitespaces))
        }
        return r
    }

    private static let session = URLSession(configuration: .ephemeral)   // no cookies or cache kept

    /// Asks the address and hands back its answer on the main thread. A problem comes in words anyone can act on.
    func fetch(done: @escaping (Result<Any, Problem>) -> Void) -> URLSessionDataTask? {
        let request: URLRequest
        do { request = try urlRequest() } catch { done(.failure(error as? Problem ?? Problem("That request can’t be sent."))); return nil }
        let task = Self.session.dataTask(with: request) { data, response, error in
            let result: Result<Any, Problem>
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let error = error as? URLError {
                result = .failure(Problem(error.code == .appTransportSecurityRequiresSecureConnection ? "Use a link that starts with https://."
                                          : "Couldn’t reach it: \(error.localizedDescription)"))
            } else if code == 401 || code == 403 {
                result = .failure(Problem("The service refused your key (\(code)). Copy a fresh one."))
            } else if !(200..<300).contains(code) {
                result = .failure(Problem("The service answered with error \(code)."))
            } else if let data, data.count <= 5_000_000, let json = try? JSONSerialization.jsonObject(with: data) {
                result = .success(json)
            } else {
                result = .failure(Problem((data?.count ?? 0) > 5_000_000 ? "The answer is too big. Ask for less data." : "The link gave a web page or text, not data. Look for its “API” link."))
            }
            DispatchQueue.main.async { done(result) }
        }
        task.resume()
        return task
    }
}

/// Where numbers sit in an answer: keys and list positions, "*" standing for every item of a list.
enum Numbers {
    struct Found: Hashable { let path: [String]; let label: String }

    static func number(_ any: Any) -> Double? {
        if let n = any as? NSNumber { return CFGetTypeID(n) == CFBooleanGetTypeID() ? nil : n.doubleValue }
        if let s = any as? String, let d = Double(s), d.isFinite { return d }   // many services send "97000.1"
        return nil
    }

    static func values(at path: [String], in json: Any) -> [Double] {
        guard let key = path.first else { return number(json).map { [$0] } ?? [] }
        let rest = Array(path.dropFirst())
        if let list = json as? [Any] {
            if key == "*" { return list.flatMap { values(at: rest, in: $0) } }
            guard let i = Int(key), list.indices.contains(i) else { return [] }
            return values(at: rest, in: list[i])
        }
        return (json as? [String: Any])?[key].map { values(at: rest, in: $0) } ?? []
    }

    /// Single numbers, and lists of them that can be drawn.
    static func scan(_ json: Any) -> (singles: [Found], lists: [Found]) {
        var singles: [Found] = [], lists: [Found] = []
        func name(_ path: [String]) -> String {
            let words = path.filter { $0 != "*" }.map { Int($0).map { "#\($0 + 1)" } ?? $0 }
            return words.isEmpty ? "value" : words.joined(separator: " › ")
        }
        func walk(_ any: Any, _ path: [String]) {
            guard path.count < 6, singles.count < 60, lists.count < 30 else { return }
            if let object = any as? [String: Any] {
                for key in object.keys.sorted() { walk(object[key]!, path + [key]) }
            } else if let list = any as? [Any] {
                if list.count == 1 { walk(list[0], path + ["0"]); return }
                guard let first = list.first else { return }
                var inner: [[String]] = [[]]
                if let o = first as? [String: Any] { inner = o.keys.sorted().map { [$0] } }
                else if let a = first as? [Any] { inner = a.indices.map { [String($0)] } }
                for more in inner {
                    let full = path + ["*"] + more, count = values(at: full, in: json).count
                    if count > 1 { lists.append(Found(path: full, label: "\(name(full)) (\(count) points)")) }
                }
            } else if let v = number(any) {
                singles.append(Found(path: path, label: "\(name(path)): \(v.formatted(.number.precision(.fractionLength(0...4))))"))
            }
        }
        walk(json, [])
        return (singles, lists)
    }
}

/// The file in the widgets folder: what to show. The request, which may hold a key, is in the Keychain under `id`.
struct WebWidget: Codable, Equatable {
    var id = UUID()
    var number: [String]?
    var list: [String]?
    var newestFirst = false
    var template: String?   // the catalogue entry it was added from

    static let fileExtension = "widget"

    func reading(from json: Any) -> Widgets.Reading? {
        var points = list.map { Numbers.values(at: $0, in: json) } ?? []
        if newestFirst { points.reverse() }
        points = Array(points.suffix(500))
        guard let shown = number.flatMap({ Numbers.values(at: $0, in: json).first }) ?? points.last else { return nil }
        return Widgets.Reading(title: nil, value: shown.formatted(.number.precision(.fractionLength(0...2))), detail: nil, points: points)
    }

    static func load(_ file: URL) -> WebWidget? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(WebWidget.self, from: $0) } }

    /// A file name from what was typed, never overwriting another widget.
    static func fileName(for name: String, in folder: URL, replacing old: String?) -> String {
        var base = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasPrefix(".") { base.removeFirst() }
        if base.isEmpty { base = "Widget" }
        var file = "\(base).\(fileExtension)", n = 2
        while file != old && FileManager.default.fileExists(atPath: folder.appending(path: file).path) { file = "\(base) \(n).\(fileExtension)"; n += 1 }
        return file
    }

    private var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "MacPad.widgets", kSecAttrAccount as String: id.uuidString] }

    /// Call off the main thread: a Keychain prompt there would stall the event tap.
    func request() -> WebRequest? {
        var out: CFTypeRef?
        guard SecItemCopyMatching(query.merging([kSecReturnData as String: true]) { a, _ in a } as CFDictionary, &out) == errSecSuccess else { return nil }
        return (out as? Data).flatMap { try? JSONDecoder().decode(WebRequest.self, from: $0) }
    }

    func save(_ request: WebRequest, as name: String, replacing old: String?, in folder: URL = Widgets.folder) -> String? {
        guard let secret = try? JSONEncoder().encode(request), let mine = try? JSONEncoder().encode(self) else { return nil }
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: secret] as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query.merging([kSecValueData as String: secret]) { a, _ in a } as CFDictionary, nil) }
        guard status == errSecSuccess else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = Self.fileName(for: name, in: folder, replacing: old)
        guard (try? mine.write(to: folder.appending(path: file), options: .atomic)) != nil else { return nil }
        if let old, old != file { try? FileManager.default.removeItem(at: folder.appending(path: old)) }
        return file
    }

    func delete(_ file: String, in folder: URL = Widgets.folder) {
        SecItemDelete(query as CFDictionary)
        try? FileManager.default.removeItem(at: folder.appending(path: file))
    }
}
