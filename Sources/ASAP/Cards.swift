import AppKit
import CryptoKit
import LocalAuthentication
import Security
import SwiftUI

/// The network printed in a card's corner, told apart by how its number starts. Worked out here: the number goes nowhere.
enum CardNetwork: String, Codable, CaseIterable {
    case visa, mastercard, rupay, amex, other

    var title: String {
        switch self {
        case .visa: "Visa"
        case .mastercard: "Mastercard"
        case .rupay: "RuPay"
        case .amex: "American Express"
        case .other: "Other"
        }
    }

    // shortcut: prefix ranges only; some RuPay ranges are shared with Discover and JCB, so the form lets the network be picked by hand.
    static func detect(_ number: String) -> CardNetwork {
        func lead(_ n: Int) -> Int { number.count >= n ? Int(number.prefix(n)) ?? 0 : 0 }
        if lead(1) == 4 { return .visa }
        if (51...55).contains(lead(2)) || (2221...2720).contains(lead(4)) { return .mastercard }
        if [34, 37].contains(lead(2)) { return .amex }
        if [60, 65, 81, 82].contains(lead(2)) || [508, 353, 356].contains(lead(3)) { return .rupay }
        return .other
    }
}

/// A bank picked by hand, for its colours. They are close to the bank's own, not its card art, which only issuers can get.
enum CardBank: String, Codable, CaseIterable {
    case hdfc, icici, sbi, axis, kotak, idfc, indusind, yes, rbl, au, federal, baroda, pnb, onecard, amex, other

    var title: String { look.0 }
    var colors: [Color] { [Color(hex: look.1), Color(hex: look.2)] }

    private var look: (String, UInt32, UInt32) {
        switch self {
        case .hdfc: ("HDFC Bank", 0x0A2A6B, 0x001440)
        case .icici: ("ICICI Bank", 0xB75A1E, 0x6E1F1F)
        case .sbi: ("SBI", 0x1E74C9, 0x0B3D78)
        case .axis: ("Axis Bank", 0x97144D, 0x4E0A28)
        case .kotak: ("Kotak", 0xD71920, 0x7A0C10)
        case .idfc: ("IDFC FIRST Bank", 0x9D1D27, 0x4F0F14)
        case .indusind: ("IndusInd Bank", 0x8A2A1B, 0x3E120C)
        case .yes: ("YES BANK", 0x0054A6, 0x002B55)
        case .rbl: ("RBL Bank", 0x21317D, 0x10173D)
        case .au: ("AU Bank", 0x6E2D8B, 0x35123F)
        case .federal: ("Federal Bank", 0x0B4EA2, 0x072E62)
        case .baroda: ("Bank of Baroda", 0xF15A29, 0x9E3512)
        case .pnb: ("PNB", 0xA20E37, 0x55071D)
        case .onecard: ("OneCard", 0x2B2B2B, 0x0E0E0E)
        case .amex: ("American Express", 0x8E9AA6, 0x505A66)
        case .other: ("Other", 0x454545, 0x262626)
        }
    }
}

extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
}

struct PaymentCard: Codable, Identifiable, Equatable {
    var id = UUID()
    var number = ""             // digits only
    var holder = ""
    var expiry = ""             // MM/YY
    var cvv = ""                // optional
    var bank = CardBank.other
    var label = ""              // the card's own name, such as Millennia
    var debit = false
    var chosenNetwork: CardNetwork?
    var color: UInt32?          // instead of the bank's colours

    /// A picked colour as the 0xRRGGBB that is saved.
    static func hex(_ color: NSColor) -> UInt32? {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        return [c.redComponent, c.greenComponent, c.blueComponent].reduce(0) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) }
    }

    var network: CardNetwork { chosenNetwork ?? .detect(number) }
    var colors: [Color] { color.map { [Color(hex: $0), Color(hex: $0).mix(black: 0.45)] } ?? bank.colors }

    /// The number in the blocks it is printed in. Without `reveal`, only the last four digits show.
    func printed(reveal: Bool) -> String {
        let amex = network == .amex
        let length = max(number.count, amex ? 15 : 16)
        let shown = (0..<length).map { i -> Character in
            guard i < number.count else { return "•" }
            return reveal || (number.count > 4 && i >= number.count - 4) ? number[number.index(number.startIndex, offsetBy: i)] : "•"
        }
        var blocks: [String] = [], at = 0
        for size in amex ? [4, 6, 5] : [4, 4, 4, 4, 3] where at < length {
            blocks.append(String(shown[at..<min(at + size, length)]))
            at += size
        }
        return blocks.joined(separator: " ")
    }

    /// The check digit every card number carries.
    static func luhn(_ number: String) -> Bool {
        let digits = number.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count), digits.count == number.count, digits.contains(where: { $0 > 0 }) else { return false }
        return digits.reversed().enumerated().reduce(0) { $0 + ($1.offset % 2 == 1 ? ($1.element * 2 > 9 ? $1.element * 2 - 9 : $1.element * 2) : $1.element) } % 10 == 0
    }

    /// "8/28", "0828" and "08/2028" all read as "08/28". nil when it is not a month and a year.
    static func expiry(_ text: String) -> String? {
        var parts = text.split(separator: "/", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 1, parts[0].count == 4 { parts = [String(parts[0].prefix(2)), String(parts[0].suffix(2))] }
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) }),
              let month = Int(parts[0]), (1...12).contains(month), [2, 4].contains(parts[1].count), let year = Int(parts[1]), year >= 0 else { return nil }
        return String(format: "%02d/%02d", month, year % 100)
    }

    func expired(now: Date = Date()) -> Bool {
        guard let text = Self.expiry(expiry), let month = Int(text.prefix(2)), let year = Int(text.suffix(2)) else { return false }
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: now)
        return (2000 + year, month) < (today.year!, today.month!)
    }

    /// Why the card cannot be saved, or nil when it can.
    var problem: String? {
        if !Self.luhn(number) { return "Check the card number." }
        if Self.expiry(expiry) == nil { return "Expiry is month/year, such as 08/28." }
        if !cvv.isEmpty && !((3...4).contains(cvv.count) && cvv.allSatisfy(\.isNumber)) { return "CVV is 3 or 4 digits." }
        return nil
    }
}

private extension Color {
    func mix(black: Double) -> Color {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .darkGray
        return Color(red: c.redComponent * (1 - black), green: c.greenComponent * (1 - black), blue: c.blueComponent * (1 - black))
    }
}

/// The saved cards. They live in the login Keychain and nowhere else.
/// The saved cards, encrypted to a Secure Enclave key that only Touch ID or the login password unlocks.
/// The login Keychain can't offer that here: it asks for its password again after every rebuild.
struct SealedCards: Codable {
    var key: Data          // the enclave's handle to the private key: useless on any other Mac
    var ephemeral: Data
    var box: Data

    static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ASAP/cards.sealed")

    /// Needs only the public half, so saving never prompts.
    static func seal(_ data: Data, to key: P256.KeyAgreement.PublicKey, handle: Data) throws -> SealedCards {
        let once = P256.KeyAgreement.PrivateKey()
        let secret = try once.sharedSecretFromKeyAgreement(with: key)
        guard let box = try AES.GCM.seal(data, using: symmetric(secret)).combined else { throw CryptoKitError.incorrectParameterSize }
        return SealedCards(key: handle, ephemeral: once.publicKey.rawRepresentation, box: box)
    }

    func open(_ agree: (P256.KeyAgreement.PublicKey) throws -> SharedSecret) throws -> Data {
        let secret = try agree(P256.KeyAgreement.PublicKey(rawRepresentation: ephemeral))
        return try AES.GCM.open(AES.GCM.SealedBox(combined: box), using: Self.symmetric(secret))
    }

    private static func symmetric(_ secret: SharedSecret) -> SymmetricKey {
        secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data("ASAP.cards".utf8), sharedInfo: Data(), outputByteCount: 32)
    }
}

@Observable final class CardStore {
    static let shared = CardStore()
    private(set) var cards: [PaymentCard] = []
    var selected = 0 { didSet { if selected != oldValue { hide() } } }
    private(set) var revealed = false
    private(set) var authenticating = false
    private(set) var problem: String?
    private var loaded = false          // never write over cards that could not be read
    private var session = 0
    private var asking: LAContext?       // kept while its prompt is up: releasing it cancels the prompt

    var current: PaymentCard? { cards.indices.contains(selected) ? cards[selected] : cards.first }

    private static let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                               kSecAttrService as String: "MacPad.cards", kSecAttrAccount as String: "cards"]

    /// Off the main thread: a prompt there would stall the event tap.
    func load() {
        guard !loaded, !authenticating else { return }
        authenticating = true   // keeps the screen up while the prompt has the focus
        problem = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Self.read() }
            DispatchQueue.main.async {
                self.authenticating = false
                switch result {
                case .success(let found):
                    self.cards = found.cards
                    self.loaded = true
                    if found.old { _ = self.write(found.cards) }   // moves them behind Touch ID; the Keychain copy is left alone
                    self.addTestCardsIfAsked()
                case .failure(let error):
                    self.problem = "Your cards weren't unlocked. Close Cards and open it again to retry.\n\(error.localizedDescription)"
                }
            }
        }
    }

    /// `old` when they came from the Keychain, where earlier versions kept them.
    private static func read() throws -> (cards: [PaymentCard], old: Bool) {
        if SecureEnclave.isAvailable, FileManager.default.fileExists(atPath: SealedCards.file.path) {
            let sealed = try JSONDecoder().decode(SealedCards.self, from: Data(contentsOf: SealedCards.file))
            let context = LAContext()
            context.localizedReason = "unlock your saved cards"
            let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: sealed.key, authenticationContext: context)
            let data = try sealed.open { try key.sharedSecretFromKeyAgreement(with: $0) }
            return (try JSONDecoder().decode([PaymentCard].self, from: data), false)
        }
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData as String: true]) { a, _ in a } as CFDictionary, &out)
        if status == errSecItemNotFound { return ([], false) }
        guard status == errSecSuccess, let data = out as? Data else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        return (try JSONDecoder().decode([PaymentCard].self, from: data), true)
    }

    private static func seal(_ data: Data) throws {
        let handle: Data, publicKey: P256.KeyAgreement.PublicKey
        if let old = try? Data(contentsOf: SealedCards.file) {
            handle = try JSONDecoder().decode(SealedCards.self, from: old).key
            publicKey = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: handle).publicKey
        } else {
            var error: Unmanaged<CFError>?
            guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                                                               [.privateKeyUsage, .userPresence], &error) else {
                throw error!.takeRetainedValue() as Error
            }
            let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
            (handle, publicKey) = (key.dataRepresentation, key.publicKey)
        }
        let sealed = try SealedCards.seal(data, to: publicKey, handle: handle)
        try FileManager.default.createDirectory(at: SealedCards.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(sealed).write(to: SealedCards.file, options: .atomic)
    }

    /// The payment industry's published test numbers: they pass the checks and are nobody's card.
    static let testCards = [
        PaymentCard(number: "4111111111111111", holder: "Test Visa", expiry: "12/30", bank: .hdfc, label: "Test"),
        PaymentCard(number: "5555555555554444", holder: "Test Mastercard", expiry: "11/29", bank: .icici, label: "Test", debit: true),
        PaymentCard(number: "378282246310005", holder: "Test Amex", expiry: "10/28", bank: .amex, label: "Test"),
    ]

    /// `open build/ASAP.app --args --test-cards` adds them beside the saved ones. Releases ignore it.
    private func addTestCardsIfAsked() {
        guard CommandLine.arguments.contains("--test-cards"), Bundle.main.object(forInfoDictionaryKey: "ASAPRelease") as? String != "yes" else { return }
        let missing = Self.testCards.filter { test in !cards.contains { $0.number == test.number } }
        if !missing.isEmpty { _ = write(cards + missing) }
    }

    /// False when it could not be saved; the list is then left as it was.
    private func write(_ new: [PaymentCard]) -> Bool {
        guard loaded, let data = try? JSONEncoder().encode(new) else { return false }
        if SecureEnclave.isAvailable {
            guard (try? Self.seal(data)) != nil else { return false }
        } else {   // a Mac without an enclave stays on the Keychain
            var status = SecItemUpdate(Self.query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
            if status == errSecItemNotFound { status = SecItemAdd(Self.query.merging([kSecValueData as String: data]) { a, _ in a } as CFDictionary, nil) }
            guard status == errSecSuccess else { return false }
        }
        cards = new
        return true
    }

    func save(_ card: PaymentCard) -> Bool {
        var new = cards
        if let i = new.firstIndex(where: { $0.id == card.id }) { new[i] = card } else { new.insert(card, at: 0) }
        return write(new)
    }

    func remove(_ id: UUID) -> Bool {
        guard write(cards.filter { $0.id != id }) else { return false }
        selected = 0
        return true
    }

    /// Round and round the stack.
    func step(_ d: Int) { if !cards.isEmpty { selected = ((selected + d) % cards.count + cards.count) % cards.count } }

    /// Hides the details, or shows them after Touch ID or the login password.
    func toggleDetails() {
        if revealed { return hide() }
        guard !authenticating, current != nil else { return }
        authenticating = true
        let asked = session
        let context = LAContext()
        asking = context
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "show your card details") { ok, _ in
            DispatchQueue.main.async {
                self.authenticating = false
                if ok && asked == self.session { self.revealed = true }   // not if the screen or card changed meanwhile
            }
        }
    }

    func hide() {
        session += 1
        revealed = false
        asking?.invalidate()
        asking = nil
    }

    /// Kept off Universal Clipboard, and marked as secret for clipboard managers that honour the mark.
    static func copy(_ text: String) {
        let secret = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        NSPasteboard.general.prepareForNewContents(with: .currentHostOnly)
        NSPasteboard.general.setString(text, forType: .string)
        NSPasteboard.general.setString("", forType: secret)
    }
}

private enum NetworkArt {
    static let visa = NSImage(data: Data(visaSVG.utf8))
    static let rupay = NSImage(data: Data(rupaySVG.utf8))
    // Both from Wikimedia Commons, their colours turned white where needed for a coloured card. The marks belong to their networks.
    private static let visaSVG = #"<svg xmlns="http://www.w3.org/2000/svg" version="1.1" x="0px" y="0px" width="1000.046" height="323.65302" viewBox="0 0 1000.046 323.653" enable-background="new 0 0 258.381 161.154"><defs /><g transform="matrix(4.4299631,0,0,4.4299631,-81.165783,-105.04783)"><polygon points="116.145,95.719 97.858,95.719 109.296,24.995 127.582,24.995 " style="fill:#ffffff" /><path d="m 182.437,26.724 c -3.607,-1.431 -9.328,-3.011 -16.402,-3.011 -18.059,0 -30.776,9.63 -30.854,23.398 -0.15,10.158 9.105,15.8 16.027,19.187 7.075,3.461 9.48,5.72 9.48,8.805 -0.072,4.738 -5.717,6.922 -10.982,6.922 -7.301,0 -11.213,-1.126 -17.158,-3.762 l -2.408,-1.13 -2.559,15.876 c 4.289,1.954 12.191,3.688 20.395,3.764 19.188,0 31.68,-9.481 31.828,-24.153 0.073,-8.051 -4.814,-14.22 -15.35,-19.261 -6.396,-3.236 -10.313,-5.418 -10.313,-8.729 0.075,-3.01 3.313,-6.093 10.533,-6.093 5.945,-0.151 10.313,1.278 13.622,2.708 l 1.654,0.751 2.487,-15.272 0,0 z" style="fill:#ffffff" /><path d="m 206.742,70.664 c 1.506,-4.063 7.301,-19.788 7.301,-19.788 -0.076,0.151 1.503,-4.138 2.406,-6.771 l 1.278,6.094 c 0,0 3.463,16.929 4.215,20.465 -2.858,0 -11.588,0 -15.2,0 l 0,0 z m 22.573,-45.669 -14.145,0 c -4.362,0 -7.676,1.278 -9.558,5.868 l -27.163,64.855 19.188,0 c 0,0 3.159,-8.729 3.838,-10.609 2.105,0 20.771,0 23.479,0 0.525,2.483 2.182,10.609 2.182,10.609 l 16.932,0 -14.753,-70.723 0,0 z" style="fill:#ffffff" /><path d="M 82.584,24.995 64.675,73.222 62.718,63.441 C 59.407,52.155 49.023,39.893 37.435,33.796 l 16.404,61.848 19.338,0 28.744,-70.649 -19.337,0 0,0 z" style="fill:#ffffff" /><path d="m 48.045,24.995 -29.422,0 -0.301,1.429 c 22.951,5.869 38.151,20.016 44.396,37.02 L 56.322,30.94 c -1.053,-4.517 -4.289,-5.796 -8.277,-5.945 l 0,0 z" style="fill:#ffffff" /></g></svg>"#
    private static let rupaySVG = #"<svg xmlns="http://www.w3.org/2000/svg" version="1.1" viewBox="0 0 71.866997 18.905001" height="18.905001mm" width="71.866997mm"><defs /><g><g transform="matrix(0.35277777,0,0,-0.35277777,67.797845,1.4031532)"><path style="fill:#008c44;fill-opacity:1;fill-rule:nonzero;stroke:none" d="m 0,0 11.488,-22.811 -24.15,-22.822 z" /></g><g transform="matrix(0.35277777,0,0,-0.35277777,64.991459,1.4031532)"><path style="fill:#f47920;fill-opacity:1;fill-rule:nonzero;stroke:none" d="M 0,0 11.471,-22.811 -12.663,-45.633 Z" /></g><g transform="matrix(0.35277777,0,0,-0.35277777,0.01611121,14.573442)"><path style="fill:#ffffff;fill-opacity:1;fill-rule:nonzero;stroke:none" d="m 0,0 11.454,41.266 h 18.312 c 5.723,0 9.546,-0.906 11.491,-2.773 1.931,-1.852 2.303,-4.875 1.139,-9.124 -0.704,-2.503 -1.774,-4.604 -3.244,-6.264 -1.458,-1.663 -3.381,-2.978 -5.749,-3.945 2.009,-0.483 3.287,-1.442 3.86,-2.88 0.57,-1.438 0.504,-3.535 -0.188,-6.284 L 35.682,4.232 35.678,4.076 C 35.276,2.462 35.395,1.598 36.05,1.528 L 35.628,0 H 23.24 c 0.042,0.971 0.119,1.839 0.201,2.568 0.09,0.746 0.201,1.324 0.311,1.721 l 1.155,4.121 c 0.582,2.143 0.618,3.638 0.078,4.499 -0.545,0.884 -1.765,1.319 -3.691,1.319 H 16.088 L 12.118,0 Z m 18.664,23.527 h 5.576 c 1.954,0 3.396,0.279 4.285,0.856 0.893,0.582 1.556,1.565 1.945,2.987 0.403,1.446 0.304,2.454 -0.274,3.027 -0.577,0.582 -1.958,0.865 -4.129,0.865 h -5.256 z" /></g><g transform="matrix(0.35277777,0,0,-0.35277777,26.966392,3.8309332)"><path style="fill:#ffffff;fill-opacity:1;fill-rule:nonzero;stroke:none" d="m 0,0 -8.444,-30.451 h -10.261 l 1.261,4.461 c -1.806,-1.774 -3.654,-3.121 -5.517,-3.982 -1.848,-0.876 -3.798,-1.307 -5.851,-1.307 -1.697,0 -3.154,0.308 -4.327,0.919 -1.187,0.609 -2.071,1.535 -2.666,2.756 -0.528,1.069 -0.758,2.389 -0.668,3.966 0.095,1.552 0.643,4.17 1.659,7.836 L -30.438,0 h 11.224 l -4.367,-15.728 c -0.638,-2.302 -0.79,-3.92 -0.479,-4.801 0.324,-0.889 1.189,-1.348 2.593,-1.348 1.414,0 2.603,0.512 3.585,1.557 0.996,1.036 1.765,2.581 2.343,4.637 L -11.208,0 Z" /></g><g transform="matrix(0.35277777,0,0,-0.35277777,25.52981,14.573442)"><path style="fill:#ffffff;fill-opacity:1;fill-rule:nonzero;stroke:none" d="m 0,0 11.442,41.266 h 15.74 c 3.473,0 6.161,-0.205 8.078,-0.655 1.913,-0.431 3.413,-1.131 4.528,-2.118 1.397,-1.291 2.253,-2.889 2.605,-4.806 0.331,-1.917 0.135,-4.15 -0.59,-6.772 C 40.521,22.302 38.274,18.767 35.072,16.297 31.86,13.859 27.886,12.634 23.143,12.634 H 15.777 L 12.278,0 Z m 18.566,22.712 h 3.958 c 2.559,0 4.358,0.316 5.412,0.926 1.02,0.618 1.745,1.716 2.187,3.277 0.442,1.582 0.328,2.688 -0.34,3.306 -0.643,0.615 -2.286,0.926 -4.915,0.926 h -3.95 z" /></g><g transform="matrix(0.35277777,0,0,-0.35277777,44.934987,14.573442)"><path style="fill:#ffffff;fill-opacity:1;fill-rule:nonzero;stroke:none" d="m 0,0 0.114,2.892 c -1.81,-1.355 -3.643,-2.379 -5.486,-3.019 -1.835,-0.652 -3.789,-0.983 -5.882,-0.983 -3.179,0 -5.396,0.864 -6.678,2.536 -1.266,1.675 -1.474,4.08 -0.61,7.148 0.827,3.028 2.298,5.257 4.42,6.682 2.11,1.442 5.634,2.474 10.578,3.134 0.627,0.102 1.467,0.184 2.519,0.311 3.655,0.423 5.707,1.397 6.149,2.986 0.23,0.87 0.09,1.512 -0.45,1.906 -0.521,0.409 -1.495,0.61 -2.901,0.61 -1.167,0 -2.106,-0.242 -2.876,-0.745 -0.769,-0.508 -1.343,-1.25 -1.732,-2.294 h -10.943 c 0.988,3.428 3.007,6.018 6.038,7.75 3.02,1.762 7.002,2.61 11.934,2.61 2.319,0 4.396,-0.217 6.232,-0.688 1.839,-0.451 3.183,-1.094 4.055,-1.872 1.073,-0.971 1.708,-2.078 1.889,-3.302 0.209,-1.221 -0.02,-2.971 -0.66,-5.261 L 11.003,3.424 C 10.852,2.868 10.823,2.372 10.905,1.921 11.003,1.491 11.191,1.123 11.523,0.86 L 11.27,0 Z M 2.728,13.597 C 1.536,13.118 -0.013,12.659 -1.938,12.155 -4.961,11.344 -6.662,10.262 -7.03,8.923 -7.285,8.062 -7.182,7.399 -6.761,6.895 c 0.415,-0.479 1.136,-0.721 2.152,-0.721 1.863,0 3.359,0.471 4.474,1.401 1.118,0.942 1.954,2.421 2.539,4.461 0.102,0.434 0.192,0.746 0.25,0.979 z" /></g><g transform="matrix(0.35277777,0,0,-0.35277777,48.940953,18.806421)"><path style="fill:#ffffff;fill-opacity:1;fill-rule:nonzero;stroke:none" d="m 0,0 2.491,9.013 h 3.212 c 1.073,0 1.917,0.212 2.515,0.598 0.607,0.401 1.02,1.077 1.258,1.987 0.119,0.401 0.192,0.823 0.242,1.302 0.032,0.508 0.032,1.045 0,1.667 L 8.004,42.45 H 19.365 L 19.189,23.974 29.107,42.45 H 39.672 L 22.138,12.146 C 20.148,8.759 18.702,6.432 17.784,5.162 16.878,3.908 16.018,2.933 15.183,2.273 14.101,1.36 12.893,0.713 11.589,0.336 10.282,-0.049 8.292,-0.241 5.617,-0.241 c -0.77,0 -1.656,0.015 -2.614,0.065 C 2.052,-0.139 1.037,-0.082 0,0" /></g></g></svg>"#
}

/// One card, drawn the size of the front card in Figma.
struct CardFace: View {
    static let size = CGSize(width: 323, height: 204)
    let card: PaymentCard
    var reveal = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: card.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.06)).frame(width: 330, height: 330).offset(x: 110, y: -190)
                .allowsHitTesting(false)
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.bank == .other ? "" : card.bank.title).font(.system(size: 16, weight: .bold))
                    Text(card.label).font(.system(size: 11)).opacity(0.8)
                }
                .lineLimit(1)
                Spacer()
                Text(card.debit ? "DEBIT" : "CREDIT").font(.system(size: 11, weight: .medium)).opacity(0.85)
            }
            .padding(.horizontal, 22).padding(.top, 16)
            chip.offset(x: 31, y: 62)
            Image(systemName: "wave.3.right").font(.system(size: 17)).opacity(0.7).offset(x: 92, y: 74)
            Text(card.printed(reveal: reveal))
                .font(.system(size: 19, weight: .medium, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: 279, alignment: .leading).offset(x: 22, y: 119)
            VStack(alignment: .leading, spacing: 3) {
                Text(card.holder.isEmpty ? "NAME ON CARD" : card.holder.uppercased()).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                HStack(spacing: 14) {
                    Text("VALID THRU \(PaymentCard.expiry(card.expiry) ?? "MM/YY")")
                    if reveal && !card.cvv.isEmpty { Text("CVV \(card.cvv)") }
                }
                .font(.system(size: 10, design: .monospaced)).opacity(0.9)
            }
            .frame(width: 190, alignment: .leading).offset(x: 22, y: 155)
            mark.frame(width: 90, height: 40, alignment: .bottomTrailing).offset(x: 215, y: 148)
        }
        .foregroundStyle(.white)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))   // clipping alone leaves the cut-off circle clickable
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
    }

    private var chip: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.74)], startPoint: .top, endPoint: .bottom))
            .overlay {
                Path { p in
                    for y in [14.0, 30] { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: 16, y: y)); p.move(to: CGPoint(x: 33, y: y)); p.addLine(to: CGPoint(x: 49, y: y)) }
                    p.move(to: CGPoint(x: 24.5, y: 0)); p.addLine(to: CGPoint(x: 24.5, y: 10))
                    p.move(to: CGPoint(x: 24.5, y: 34)); p.addLine(to: CGPoint(x: 24.5, y: 44))
                    p.addRoundedRect(in: CGRect(x: 16, y: 10, width: 17, height: 24), cornerSize: CGSize(width: 7, height: 7))
                }
                .stroke(.black.opacity(0.3), lineWidth: 0.8)
            }
            .frame(width: 49, height: 44)
    }

    @ViewBuilder private var mark: some View {
        switch card.network {
        case .visa: if let art = NetworkArt.visa { Image(nsImage: art).resizable().scaledToFit().frame(height: 24) }
        case .rupay: if let art = NetworkArt.rupay { Image(nsImage: art).resizable().scaledToFit().frame(height: 22) }
        case .mastercard:
            VStack(spacing: 0) {
                HStack(spacing: -13) {
                    Circle().fill(Color(hex: 0xEB001B))
                    Circle().fill(Color(hex: 0xF79E1B).opacity(0.85))
                }
                .frame(width: 55, height: 34)
                Text("mastercard").font(.system(size: 9, weight: .bold))
            }
        case .amex: Text("AMEX").font(.system(size: 14, weight: .black)).padding(5).background(Color(hex: 0x1F72CD))
        case .other: EmptyView()
        }
    }
}

/// Takes the pad's place: the cards in a stack, the front one's details behind Touch ID.
struct CardsView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var store = CardStore.shared
    let edit: (PaymentCard) -> Void
    @State private var copied = ""

    var body: some View {
        let width = Layout.box.width
        ZStack {
            RoundedRectangle(cornerRadius: 40, style: .continuous).fill(.black.opacity(0.75))
            if let front = store.current {
                // A copy: deleting the last card must not leave the rows dividing by a count of zero.
                let cards = store.cards, mid = cards.firstIndex { $0.id == front.id } ?? 0
                ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
                    let depth = (i - mid + cards.count) % cards.count
                    if depth < 3 {
                        CardFace(card: card, reveal: depth == 0 && store.revealed)
                            .scaleEffect([1, 0.88, 0.78][depth])
                            .position(x: width / 2, y: [223, 181, 138][depth])
                            .zIndex(Double(3 - depth))   // all above the backdrop
                            .onTapGesture { if depth == 0 { store.toggleDetails() } else { store.selected = i } }
                            .accessibilityLabel("Card ending \(card.number.suffix(4))")
                    }
                }
                .animation(reduceMotion ? nil : .smooth(duration: 0.26), value: mid)
                if store.revealed {
                    HStack(spacing: 8) {
                        copy("Number", front.number)
                        copy("Expiry", front.expiry)
                        if !front.cvv.isEmpty { copy("CVV", front.cvv) }
                        pill("Edit") { edit(front) }
                        pill("Hide") { store.hide() }
                    }
                    .position(x: width / 2, y: 356)
                } else {
                    Button { store.toggleDetails() } label: { Text("press  ␣ space  to show details").font(Theme.font(13)) }
                        .buttonStyle(.plain).position(x: width / 2, y: 358)
                }
            } else {
                Text(store.problem ?? "No cards yet. Choose “Add Cards”.").font(Theme.font(16)).foregroundStyle(.gray)
                    .multilineTextAlignment(.center).frame(width: width - 60)
            }
        }
        .foregroundStyle(.white)
        .frame(width: width, height: Layout.box.height)
        .onChange(of: store.selected) { copied = "" }
    }

    private func copy(_ what: String, _ value: String) -> some View {
        pill(copied == what ? "Copied" : "Copy \(what)") { CardStore.copy(value); copied = what }
    }

    private func pill(_ title: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(title).font(Theme.font(12, .semibold)).padding(.horizontal, 10).frame(height: 24).background(.white.opacity(0.16), in: Capsule()) }
            .buttonStyle(.plain)
    }
}

/// The back of the pad: the details on the left, the card they make on the right. Laid out at its size on screen,
/// not scaled like the rest of the pad, so the text fields behave.
struct CardForm: View {
    var store = CardStore.shared
    @State private var card: PaymentCard
    @State private var number: String
    @State private var error: String?
    @State private var removing = false
    @FocusState private var typing: Bool
    private let editing: Bool
    private let done: () -> Void
    private let k: CGFloat

    init(editing card: PaymentCard?, k: CGFloat = 1, done: @escaping () -> Void) {
        _card = State(initialValue: card ?? PaymentCard())
        _number = State(initialValue: card?.number ?? "")
        editing = card != nil
        self.done = done
        self.k = k
    }

    var body: some View {
        FormCard(k: k, saveTitle: "Save Card", canSave: !card.number.isEmpty, done: done, save: save) {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                field(TextField("Card number", text: $number)).focused($typing)
                    .onChange(of: number) { card.number = String(number.filter { "0123456789".contains($0) }.prefix(19)); error = nil }
                field(TextField("Name on card", text: $card.holder))
                HStack(spacing: 7) {
                    field(TextField("Expiry MM/YY", text: $card.expiry))
                    field(SecureField("CVV (optional)", text: $card.cvv))
                }
                field(TextField("Card name (optional)", text: $card.label))
                menu("Type", $card.debit) {
                    Text("Credit").tag(false)
                    Text("Debit").tag(true)
                }
                menu("Bank", $card.bank) {
                    ForEach([CardBank.other] + CardBank.allCases.filter { $0 != .other }, id: \.self) { Text($0.title).tag($0) }
                }
                menu("Network", $card.chosenNetwork) {
                    Text("Auto: \(CardNetwork.detect(card.number).title)").tag(CardNetwork?.none)
                    ForEach(CardNetwork.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
                HStack(spacing: 7) {
                    ColorPicker("Card colour", selection: Binding(get: { card.colors[0] }, set: { card.color = PaymentCard.hex(NSColor($0)) }), supportsOpacity: false)
                        .font(Theme.font(12))
                    Spacer(minLength: 0)
                    chip("Bank colour", card.color == nil) { card.color = nil }
                }
            }
            .frame(width: 238)
            .onSubmit(save)   // Return in any field
            VStack(spacing: 10) {
                CardFace(card: card, reveal: true).scaleEffect(0.5).frame(width: CardFace.size.width / 2, height: CardFace.size.height / 2)
                    .accessibilityLabel("Preview")
                Text(error ?? (card.expired() ? "This card has expired." : "Encrypted and kept on this Mac."))
                    .font(Theme.font(11)).foregroundStyle(error == nil ? Color.gray : .red)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if editing {
                    chip(removing ? "Confirm delete" : "Delete card", removing) {
                        if !removing { removing = true }
                        else if store.remove(card.id) { done() }
                        else { error = "It could not be deleted." }
                    }
                }
            }
            .frame(width: 164)
        }
        .padding(.horizontal, 13).padding(.vertical, 16)
        }
        .onAppear {
            store.load()
            // Once the flip is over and the panel takes keys.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { typing = true }
        }
    }

    private func field<F: View>(_ f: F) -> some View { f.field(size: 12, height: 32) }
    private func menu<V: Hashable>(_ title: String, _ selection: Binding<V>, @ViewBuilder _ choices: () -> some View) -> some View {
        HStack(spacing: 7) {
            Text(title).font(Theme.font(12)).frame(width: 52, alignment: .leading)
            Picker(title, selection: selection, content: choices).labelsHidden().pickerStyle(.menu).controlSize(.small)
        }
    }

    private func chip(_ title: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(title).font(Theme.font(11, on ? .semibold : .regular)).lineLimit(1).padding(.horizontal, 8).frame(height: 20)
                .background(on ? Color.accentColor : Color.white.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func save() {
        if let problem = card.problem { error = problem; return }
        var card = card
        card.expiry = PaymentCard.expiry(card.expiry)!
        // The card just saved comes back to the front of the stack.
        if store.save(card) { store.selected = store.cards.firstIndex { $0.id == card.id } ?? 0; done() } else { error = store.problem ?? "It could not be saved. Try again." }
    }
}
