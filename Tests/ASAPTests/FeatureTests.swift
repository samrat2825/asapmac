import CryptoKit
import XCTest
@testable import ASAP

final class FeatureTests: XCTestCase {
    func testShelfScrollsToTheLastTile() {
        let zones = Layout.zones(buttons: [.copy], shelfScroll: Layout.maxShelfScroll)
        XCTAssertEqual(zones.last { $0.frame.minY < Layout.box.minY }?.title, Layout.shelf.last?.title)
    }

    func testChatIsOnTheShelfOnlyWhereTheModelRuns() {
        let was = Layout.chatAvailable
        defer { Layout.chatAvailable = was }
        Layout.chatAvailable = false
        XCTAssertFalse(Layout.shelf.contains(.chat))
        Layout.chatAvailable = true
        XCTAssertTrue(Layout.shelf.contains(.chat))
    }

    func testIconsLoad() {
        let folder = URL(fileURLWithPath: #filePath).appending(path: "../../../Assets/icons").standardized
        for name in ["chat-mascot", "send", "copy", "ai-sparkles", "ai-refresh", "ai-reset", "pad-pause", "speed-gauge", "speed-chevron", "speed-restart", "speed-pause", "speed-ping", "speed-upload", "timer-clock", "timer-clock-compact", "timer-pause", "timer-stop", "pad-brightness", "pad-volume", "card-nfc", "card-copy", "card-space", "breathe-ring", "breathe-mascot", "contacts-trash", "gesture-dots", "settings-layout", "settings-grip"] + (Layout.defaultRow + Layout.builtIn).compactMap(\.iconName) { XCTAssertNotNil(Icons.load(name, in: folder), name) }
    }

    func testResetTimeAfterTheElapsedPart() {
        let limits = AILimits.parse("Current session: 14% used · 2h 17m of 5h · resets Dec 29 at 3:50am (Asia/Calcutta)")
        XCTAssertEqual(limits?.session?.left, 86)
        XCTAssertNotNil(limits?.session?.resets)
    }

    func testLogosLoad() {
        let folder = URL(fileURLWithPath: #filePath).appending(path: "../../../Assets/icons").standardized
        for name in ["ai-claude", "ai-chatgpt", "ai-gemini", "card-chip", "card-amex"] { XCTAssertNotNil(Icons.logo(name, in: folder), name) }
    }

    func testCardStackPlaces() {
        for n in [1, 2, 3, 5] {
            XCTAssertEqual((0..<n).map { CardStack.place($0, turn: 0, of: n).depth }, (0..<n).map(Double.init))
            XCTAssertEqual((0..<n).map { CardStack.place($0, turn: 0, of: n).opacity }, Array(repeating: 1.0, count: n))   // every card shows
            XCTAssertGreaterThan(CardStack.y(Double(n - 1), of: n) - CardFace.size.height * CardStack.scale(Double(n - 1), of: n) / 2, 0)
            // Where a card goes from one end of the stack to the other, it cannot be seen on either side.
            XCTAssertGreaterThanOrEqual(CardStack.y(CardStack.place(0, turn: 0.499, of: n).depth, of: n) - CardFace.size.height / 2, Layout.box.height)
            XCTAssertEqual(CardStack.place(0, turn: 0.501, of: n).opacity, 0, accuracy: 0.01)
        }
    }

    func testSealedCardsOpenOnlyWithTheirKey() throws {
        let key = P256.KeyAgreement.PrivateKey()
        let data = Data("cards".utf8)
        let sealed = try SealedCards.seal(data, to: key.publicKey, handle: Data())
        XCTAssertNil(sealed.box.range(of: data))
        XCTAssertEqual(try sealed.open { try key.sharedSecretFromKeyAgreement(with: $0) }, data)
        let other = P256.KeyAgreement.PrivateKey()
        XCTAssertThrowsError(try sealed.open { try other.sharedSecretFromKeyAgreement(with: $0) })
    }

    func testTestCardsAreValidAndTheMascotFollowsTheNextTask() {
        for card in CardStore.testCards { XCTAssertNil(card.problem, card.holder) }
        XCTAssertTrue(Onboarding.line(tried: [], key: "Right ⌘").contains("bring me up"))
        XCTAssertTrue(Onboarding.line(tried: [.hold], key: "Right ⌘").contains("twice"))
        XCTAssertTrue(Onboarding.line(tried: [], picked: .scroll, key: "Right ⌘").contains("Swipe"))
        XCTAssertTrue(Onboarding.line(tried: Set(Onboarding.Try.allCases), key: "Right ⌘").contains("natural"))
        let model = Onboarding()
        model.picked = .scroll
        model.tried.insert(.scroll)
        XCTAssertNil(model.picked)   // the bubble moves on once the picked lesson is done
    }

    func testWelcomeIsForFirstInstallsOnly() {
        let store = UserDefaults(suiteName: "ASAPTests.welcome")!
        func fresh() { store.removePersistentDomain(forName: "ASAPTests.welcome") }
        fresh()
        XCTAssertTrue(Onboarding.due(in: store, hasSettings: false))
        XCTAssertTrue(Onboarding.due(in: store, hasSettings: true))   // quit half way: the file is there now
        Onboarding.done(in: store)
        XCTAssertFalse(Onboarding.due(in: store, hasSettings: true))
        fresh()
        XCTAssertFalse(Onboarding.due(in: store, hasSettings: true))   // an update
        fresh()
    }

    func testCardNetworkIsReadFromTheNumber() {
        XCTAssertEqual(CardNetwork.detect("4111111111111111"), .visa)
        for n in ["51", "55", "2221", "2720"] { XCTAssertEqual(CardNetwork.detect(n), .mastercard) }
        XCTAssertEqual(CardNetwork.detect("2721"), .other)
        XCTAssertEqual(CardNetwork.detect("378282246310005"), .amex)
        for n in ["607", "6521", "817", "508"] { XCTAssertEqual(CardNetwork.detect(n), .rupay) }
        XCTAssertEqual(CardNetwork.detect(""), .other)
    }

    func testCardNumberIsCheckedAndMasked() {
        XCTAssertTrue(PaymentCard.luhn("4111111111111111"))
        XCTAssertFalse(PaymentCard.luhn("4111111111111112"))
        XCTAssertFalse(PaymentCard.luhn("0000000000000000"))
        var card = PaymentCard(number: "4111111111111111")
        XCTAssertEqual(card.printed(reveal: false), "•••• •••• •••• 1111")
        XCTAssertEqual(card.printed(reveal: true), "4111 1111 1111 1111")
        card.number = "41"
        XCTAssertEqual(card.printed(reveal: false), "•••• •••• •••• ••••")
        card.number = "378282246310005"
        XCTAssertEqual(card.printed(reveal: true), "3782 822463 10005")
    }

    func testCardExpiry() {
        for text in ["8/28", "0828", "08/2028", "08 / 28"] { XCTAssertEqual(PaymentCard.expiry(text) ?? "", "08/28") }
        for text in ["13/28", "0/28", "8", "08/8", "ab/cd", ""] { XCTAssertTrue(PaymentCard.expiry(text) == nil) }
        let now = Date(timeIntervalSince1970: 1_798_000_000)   // December 2026
        XCTAssertTrue(PaymentCard(expiry: "11/26").expired(now: now))
        XCTAssertFalse(PaymentCard(expiry: "12/26").expired(now: now))
    }

    func testUsageNamesNeverCarryWhatAButtonOpens() {
        XCTAssertEqual(Usage.name(.openApp("com.example.secret")), "openApp")
        XCTAssertEqual(Usage.name(.openFolder("/Users/someone/private")), "openFolder")
        XCTAssertEqual(Usage.name(.snippet(UUID())), "snippet")
        XCTAssertEqual(Usage.name(.mirror), "mirror")
    }

    func testFeedbackLinkAddsOnlyTheVersions() {
        XCTAssertEqual(Feedback.url("https://tally.so/r/abc", app: "1.0", macOS: "14.2")?.absoluteString ?? "", "https://tally.so/r/abc?app_version=1.0&macos_version=14.2")
        XCTAssertTrue(Feedback.url("", app: "1", macOS: "14") == nil)
        XCTAssertTrue(Feedback.url("file:///etc/passwd", app: "1", macOS: "14") == nil)
    }

    func testCardsFitTheScreenTheyAreOn() {
        XCTAssertEqual(NotchPanel.fit(screenWidth: 1512), 1)              // 14", as drawn
        XCTAssertEqual(NotchPanel.fit(screenWidth: 1728), 1728.0 / 1512)  // 16"
        XCTAssertEqual(NotchPanel.fit(screenWidth: 3840), 1.35)
        XCTAssertEqual(NotchPanel.fit(screenWidth: 1024), 0.85)
    }

    func testTimerIslandOpensOnlyWhenWanted() {
        XCTAssertEqual(TimerModel.Island.running(ringing: false, hovering: false, age: 0, tucked: false), .open)
        XCTAssertEqual(TimerModel.Island.running(ringing: false, hovering: false, age: 5, tucked: false), .compact)
        XCTAssertEqual(TimerModel.Island.running(ringing: false, hovering: true, age: 5, tucked: false), .open)
        XCTAssertEqual(TimerModel.Island.running(ringing: false, hovering: true, age: 0, tucked: true), .compact)
        XCTAssertEqual(TimerModel.Island.running(ringing: true, hovering: false, age: 5, tucked: true), .open)
    }

    func testBreathIsThreeInThreeHeldFourOut() {
        XCTAssertEqual(Breath(at: 0).second, 3)
        XCTAssertEqual(Breath(at: 2.9).phase, .inhale)
        XCTAssertEqual(Breath(at: 3).phase, .hold)
        XCTAssertEqual(Breath(at: 3).fill, 1)
        XCTAssertEqual(Breath(at: 6).phase, .exhale)
        XCTAssertEqual(Breath(at: 6).second, 4)
        XCTAssertEqual(Breath(at: 9.9).second, 1)
        XCTAssertEqual(Breath(at: 10).phase, .inhale)
    }

    func testSpeedIsReadWhileTesting() {
        let live = "Downlink: 9.343 Mbps, 0 RPM - Uplink: 0.000 Mbps, 0 RPM\r\u{1B}[2K\rDownlink: 1.2 Gbps, 0 RPM - Uplink: 57.216 Mbps, 0 RPM"
        XCTAssertEqual(SpeedTest.reading(from: live), SpeedTest.Reading(down: 1200, up: 57))
        XCTAssertEqual(SpeedTest.reading(from: "offline"), SpeedTest.Reading())
        XCTAssertEqual(SpeedTest.ping(from: "icmp_seq=0 time=31.6 ms\nicmp_seq=1 time=24.4 ms"), 24)
    }

    func testFavoriteMonogramsTellPeopleApart() {
        func labels(_ names: String...) -> [String] {
            let people = names.map { Favorite(name: $0, handle: "") }
            return people.map { $0.monogram(among: people) }
        }
        XCTAssertEqual(labels("Asha Rao", "Bela Shah"), ["AR", "BS"])
        XCTAssertEqual(labels("asha Rao", "Anil", "Anita"), ["As", "Anil", "Anit"])
        XCTAssertEqual(labels("Asha Rao", "Asha Shah"), ["As R", "As S"])
    }

    func testFavoriteLinks() {
        let p = Favorite(name: "Asha Rao", handle: "+91 98765-43210")
        XCTAssertEqual(p.url(.facetime)?.absoluteString, "facetime://+919876543210")
        XCTAssertEqual(p.url(.message)?.absoluteString, "imessage:+919876543210")
        XCTAssertEqual(p.url(.whatsapp)?.absoluteString, "whatsapp://send?phone=919876543210")
        XCTAssertEqual(p.initials, "AR")
        XCTAssertNil(Favorite(name: "", handle: "98765 43210").url(.whatsapp))   // no country code
        XCTAssertEqual(Favorite(name: "", handle: "0044 20 7946 0000").url(.whatsapp)?.absoluteString, "whatsapp://send?phone=442079460000")
        let mail = Favorite(name: "", handle: "a.b@example.com")
        XCTAssertEqual(mail.url(.facetime)?.absoluteString, "facetime://a.b@example.com")
        XCTAssertNil(mail.url(.whatsapp))
        XCTAssertNil(Favorite(name: "", handle: " + ").url(.facetime))
    }

    func testLimitsAreReadAsWhatIsLeft() {
        let now = Date(timeIntervalSince1970: 1_798_352_000)   // 27 Dec 2026
        let l = AILimits.parse("""
        You are currently using your subscription

        Current session: 13% used · resets Dec 27 at 12pm (Asia/Calcutta)
        Current week (all models): 14% used · resets Jan 2, 2027 at 6:30am (Asia/Calcutta)
        """, now: now)
        XCTAssertEqual(l?.session?.left, 87)
        XCTAssertEqual(l?.week?.left, 86)
        XCTAssertEqual(l?.session?.resets, ISO8601DateFormatter().date(from: "2026-12-27T06:30:00Z"))
        XCTAssertEqual(l?.week?.resets, ISO8601DateFormatter().date(from: "2027-01-02T01:00:00Z"))
        let fresh = AILimits.parse("Current session: 0% used")
        XCTAssertEqual(fresh?.session?.left, 100)
        XCTAssertNil(fresh?.week)
        XCTAssertNil(AILimits.parse("Not logged in"))
    }

    func testClickOpensTheButtonUnderTheFinger() {
        let zones = Layout.zones(buttons: [.copy, .paste])
        func at(_ x: Double, _ y: Double) -> Int { Layout.zone(in: zones, at: CGPoint(x: x, y: y)) }
        func open(_ fingers: [(Int, CGPoint)]) -> String? { Layout.clicked(in: zones, fingers: fingers.map { (landed: $0.0, at: $0.1) }).map { zones[$0].title } }
        let copy = CGPoint(x: 0.3, y: 0.85), paste = CGPoint(x: 0.7, y: 0.85), pad = CGPoint(x: 0.5, y: 0.3)
        XCTAssertEqual(open([(at(0.3, 0.85), paste)]), "Paste")                 // slid from tile to tile
        XCTAssertEqual(open([(at(0.5, 0.3), copy)]), "Copy")                    // slid from the pad
        XCTAssertEqual(open([(at(0.3, 0.85), copy), (at(0.5, 0.3), pad)]), "Copy")   // thumb resting
        XCTAssertNil(open([(0, copy)]))                                         // landed on a slider
        XCTAssertNil(open([(at(0.5, 0.3), pad)]))
    }

    func testTodos() {
        let store = UserDefaults(suiteName: "ASAPTests.todos")!
        store.removePersistentDomain(forName: "ASAPTests.todos")
        let todos = Todos(store: store)
        todos.add("  ")
        todos.add("Laundry")
        todos.add("Mop")
        XCTAssertEqual(todos.items.map(\.title), ["Mop", "Laundry"])
        todos.toggle(todos.items[0].id)
        XCTAssertEqual(todos.done.map(\.title), ["Mop"])
        XCTAssertEqual(Todos(store: store).items, todos.items)
        todos.remove(todos.items[0].id)
        XCTAssertEqual(todos.items.map(\.title), ["Laundry"])
        todos.add("Dust", priority: .low)
        XCTAssertEqual(Todos(store: store).items.map(\.priority), [.low, nil])
        // Tasks saved before priorities existed must still load.
        store.set(Data(#"[{"id":"00000000-0000-0000-0000-000000000001","title":"Old","done":false}]"#.utf8), forKey: "tasks")
        XCTAssertEqual(Todos(store: store).items.map(\.title), ["Old"])
    }

    func testMascotSprites() {
        for m in Mascot.allCases where m != .none && m != .asap {
            for pose: Mascot.Pose in [.sit, .blink, .lie, .swipe, .walk(0), .walk(1), .walk(2), .walk(3)] {
                let cells = m.pixels(pose).keys
                XCTAssertFalse(cells.isEmpty)
                XCTAssertTrue(cells.allSatisfy { (0..<Mascot.columns).contains($0.x) && (0..<Mascot.rows).contains($0.y) })
            }
        }
        XCTAssertTrue(Mascot.none.pixels(.sit).isEmpty)
        // A typo in the traced path data would crash or stray outside the art.
        let art = CGRect(origin: .zero, size: MascotArt.size).insetBy(dx: -1, dy: -1)
        XCTAssertTrue(MascotArt.layers().allSatisfy { !$0.0.isEmpty && art.contains($0.0.boundingBoxOfPath) })
        // A planted foot goes back exactly as far as the body goes forward.
        for p in 0..<2 { XCTAssertEqual(Mascot.foot(p + 1).dx, Mascot.foot(p).dx - 1) }
    }

    func testPetOnlyMovesByStepping() {
        var pet = Pet()
        var roll = SystemRandomNumberGenerator()
        for i in 0..<20000 {
            let before = pet
            if i % 900 == 0 { pet.perform(.run) }
            pet.step(1.0 / 30, pointer: i % 700 < 100 ? 40 : nil) { .random(in: 0..<1, using: &roll) }
            XCTAssertTrue((0...Pet.farthest).contains(pet.x))
            XCTAssertLessThanOrEqual(abs(pet.x - before.x), Mascot.cell)
            if pet.x != before.x { XCTAssertEqual(pet.frame, before.frame + 1) }
        }
        var waiting = Pet()
        for _ in 0..<900 { waiting.step(0.1, pointer: 100) { 0.9 } }
        let there = waiting
        for _ in 0..<600 {
            waiting.step(0.1, pointer: 100) { 0.9 }
            XCTAssertEqual(waiting.x, there.x)
            XCTAssertEqual(waiting.facing, there.facing)
        }
        var away = Pet()
        away.perform(.run)
        away.step(60)
        XCTAssertLessThanOrEqual(Pet.home - away.x, 2 * Mascot.cell)     // no leap after the pad was away
    }

    func testPickedColourIsKeptAsHex() {
        XCTAssertEqual(PaymentCard.hex(NSColor(srgbRed: 1, green: 0.5, blue: 0, alpha: 1)), 0xFF8000)
        XCTAssertEqual(PaymentCard.hex(NSColor(white: 0, alpha: 1)), 0)
    }

    func testSpeedSummaryReplacesLiveSpeeds() {
        let text = """
            Downlink: 188.642 Mbps, 545 RPM - Uplink: 126.548 Mbps, 545 RPM
            ==== SUMMARY ====
            Uplink capacity: 128.867 Mbps
            Downlink capacity: 189.495 Mbps
            Responsiveness: Medium (110.011 milliseconds | 545 RPM)
            Idle Latency: 34.369 milliseconds | 1745 RPM
            """
        XCTAssertEqual(SpeedTest.reading(from: text), SpeedTest.Reading(down: 189, up: 129, ping: 34, responsiveness: 545))
    }

    func testMascotTricks() {
        XCTAssertEqual([1, 2, 3, 5].map(Mascot.Trick.init(clicks:)), [.speak, .swipe, .run, .run])
    }

    func testChatGPTLimits() {
        XCTAssertNil(AILimits.reply(Data(#"{"method":"skills/changed"}"#.utf8))?.limits)
        let line = #"{"id":1,"result":{"rateLimits":{"primary":{"usedPercent":12.4,"windowDurationMins":300,"resetsAt":100},"secondary":{"usedPercent":40,"windowDurationMins":43200}}}}"#
        XCTAssertEqual(AILimits.reply(Data(line.utf8))?.limits, AILimits.Limits(session: AILimits.Window(left: 88, resets: Date(timeIntervalSince1970: 100)), week: AILimits.Window(left: 60, resets: nil)))
        XCTAssertNotNil(AILimits.reply(Data(#"{"id":1,"error":{"code":-1}}"#.utf8)))
    }

    func testGeminiLimits() {
        XCTAssertNil(AILimits.geminiLimits(from: Data(#"{"command":{"data":{"groups":[]}}}"#.utf8)))
        let body = #"{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.64057,"reset_time":"2027-01-05T06:48:03Z"}]}]}}}"#
        let expectedReset = ISO8601DateFormatter().date(from: "2027-01-05T06:48:03Z")
        XCTAssertEqual(AILimits.geminiLimits(from: Data(body.utf8)), AILimits.Limits(session: nil, week: AILimits.Window(left: 64, resets: expectedReset)))
        let both = #"{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-5h","window":"5h","remaining_fraction":0.82,"reset_time":"2027-01-05T06:48:03Z"},{"id":"gemini-weekly","window":"weekly","reset_time":"2027-01-05T06:48:03Z"}]}]}"#
        XCTAssertEqual(AILimits.geminiLimits(from: Data(both.utf8)), AILimits.Limits(session: AILimits.Window(left: 82, resets: expectedReset), week: AILimits.Window(left: 0, resets: expectedReset)))
    }

    func testShortcut() {
        let s = Shortcut(key: 1, flags: [.maskControl, .maskAlternate], character: "s")!   // as recorded: either side
        XCTAssertTrue(s.matches(1, [.maskControl, .maskAlternate, .maskNonCoalesced]))
        XCTAssertFalse(s.matches(1, [.maskControl]))
        XCTAssertNil(Shortcut(key: 1, flags: [.maskShift], character: "s"))                      // that is typing
        XCTAssertNil(Shortcut(key: 9, flags: [.maskCommand], character: "v"))                     // pasting
        XCTAssertNil(Shortcut(key: 37, flags: [.maskControl, .maskAlternate], character: "l"))   // locks the pad
        XCTAssertNil(Shortcut(key: 122, flags: [.maskCommand], character: "\u{F704}"))           // nothing to show for it
        XCTAssertEqual(Shortcut(key: 49, flags: [.maskAlternate, .maskShift], character: " ")?.title, "⌥⇧Space")
    }

    func testSnippetSearchAndRemoval() {
        let a = Snippet(title: "Address", text: "Main Road"), b = Snippet(title: "Thanks", text: "Cheers")
        XCTAssertEqual(Snippet.matching(" road ", in: [a, b]).map(\.id), [a.id])
        XCTAssertEqual(Snippet.matching("", in: [a, b]).count, 2)
        var config = Config()
        config.snippets = [a, b]
        config.gestures = [Gesture(name: "A", action: .snippet(a.id), samples: []), Gesture(name: "B", action: .undo, samples: [])]
        config.buttonRow = [.snippet(a.id), .playPause, .next, .screenDraw]
        XCTAssertEqual(config.uses(ofSnippet: a.id), ["the “A” shape", "button slot 1"])
        config.removeSnippet(a.id)
        XCTAssertEqual(config.snippets.map(\.id), [b.id])
        XCTAssertEqual(config.gestures.map(\.name), ["B"])
        XCTAssertEqual(config.buttonRow, Layout.defaultRow)
    }

    func testOrderedShelf() {
        let widgets: [ActionSpec] = [.widget("Custom.json")]
        let ordered = Layout.orderedShelf(order: [.aiLimits, .serverMonitor], hidden: [.miniGames, .breathe], chatAvailable: false, widgets: widgets)
        XCTAssertEqual(ordered.prefix(2), [.aiLimits, .serverMonitor])
        XCTAssertFalse(ordered.contains(.miniGames))
        XCTAssertFalse(ordered.contains(.breathe))
        XCTAssertFalse(ordered.contains(.chat))
        XCTAssertEqual(ordered.last, .widget("Custom.json"))
    }

    func testStarterGesturesAreDistinctAndHaveNoShutDown() {
        let withChat = Gesture.starters(chatAvailable: true)
        let withoutChat = Gesture.starters(chatAvailable: false)
        XCTAssertEqual(withChat.count, 10)
        XCTAssertEqual(withChat.compactMap(\.swipe), SwipeWay.allCases)
        XCTAssertFalse(withChat.contains { $0.action == .shutDown })
        XCTAssertTrue(withChat.contains { $0.action == .chat })
        XCTAssertTrue(withoutChat.contains { $0.action == .miniGames })
        let templates = Shapes.templates(withChat)
        for starter in withChat where starter.swipe == nil {
            let hit = Shapes.recognize(starter.samples[0], templates: templates)
            XCTAssertEqual(hit?.template.name, starter.name)
            XCTAssertGreaterThanOrEqual(hit?.score ?? 0, Shapes.minScore)
        }
    }


    func testShapesWorkInEitherDirectionAndClosedOnesFromAnyStart() {
        let starters = Gesture.starters(chatAvailable: true).filter { $0.swipe == nil }
        let templates = Shapes.templates(starters)
        for starter in starters {
            let drawn = starter.samples[0]
            var ways = [drawn, drawn.reversed()]
            if starter.name == "O" || starter.name == "△" {
                let open = Array(drawn.dropLast())
                ways += open.indices.map { k in Array(open[k...] + open[..<k]) + [open[k]] }
            }
            for way in ways {
                let hit = Shapes.recognize(way, templates: templates)
                XCTAssertEqual(hit?.template.name, starter.name)
                XCTAssertGreaterThanOrEqual(hit?.score ?? 0, Shapes.minScore, starter.name)
            }
        }
    }

    func testDefaultShortcutsNeedTheRightHandKeys() throws {
        let s = Shortcut.snippets, comma = Shortcut.settings
        let right = CGEventFlags(rawValue: CGEventFlags([.maskCommand, .maskAlternate]).rawValue | 0x10 | 0x40)
        let left = CGEventFlags(rawValue: CGEventFlags([.maskCommand, .maskAlternate]).rawValue | 0x08 | 0x20)
        XCTAssertTrue(s.matches(1, right))
        XCTAssertFalse(s.matches(1, left))
        XCTAssertTrue(comma.matches(43, right))
        XCTAssertFalse(s.clashes(with: comma))
        let old = try JSONDecoder().decode(Shortcut.self, from: Data(#"{"key":1,"mods":786432,"title":"⌃⌥S"}"#.utf8))
        XCTAssertNil(old.sides)
        XCTAssertTrue(old.matches(1, [.maskControl, .maskAlternate]))
    }

    func testWidgetsAreOrderedHiddenRenamedAndRemoved() throws {
        let a = ActionSpec.widget("A.widget"), b = ActionSpec.widget("B.widget")
        XCTAssertEqual(try JSONDecoder().decode([ActionSpec].self, from: JSONEncoder().encode([a])), [a])
        XCTAssertEqual(Layout.orderedShelf(order: [b, .timer], hidden: [a], builtIn: [.timer, .mirror], widgets: [a, b]), [b, .timer, .mirror])
        var config = Config()
        config.shelfOrder = [a, .timer]; config.hiddenShelf = [a]; config.buttonRow = [a, .next, .previous, .screenDraw]
        config.replaceWidget("A.widget", with: "C.widget")
        XCTAssertEqual(config.shelfOrder, [.widget("C.widget"), .timer])
        XCTAssertEqual(config.hiddenShelf, [.widget("C.widget")])
        config.replaceWidget("C.widget", with: nil)
        XCTAssertEqual(config.shelfOrder, [.timer])
        XCTAssertEqual(config.buttonRow, [.playPause, .next, .previous, .screenDraw])
    }

    func testCatalogueSearchAndFilter() {
        let all = CatalogueWidget.all
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertEqual(Set(all.map(\.name)).count, all.count)
        for item in all { XCTAssertNoThrow(try WebRequest(url: item.link).urlRequest()); XCTAssertTrue(item.number != nil || item.list != nil) }
        XCTAssertEqual(all.filter { $0.matches("delhi air", in: nil) }.map(\.name), ["Delhi air quality"])
        XCTAssertTrue(all.filter { $0.matches("", in: .currency) }.allSatisfy { $0.category == .currency })
        XCTAssertTrue(all.filter { $0.matches("bitcoin", in: .weather) }.isEmpty)
    }
}
