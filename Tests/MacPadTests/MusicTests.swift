import XCTest
@testable import MacPad

final class MusicTests: XCTestCase {
    private func t(_ id: String) -> Track { Track(id: id, title: id, artist: "", art: nil) }
    private func ids(_ r: Reel) -> [String] { (-2...2).map { r[$0]?.id ?? "-" } }

    func testReelMovesBothWays() {
        var r = Reel()
        r.move(to: t("c"))
        r.seed([t("a"), t("b"), t("c")])
        r.next = [t("d"), t("e")]
        XCTAssertEqual(ids(r), ["a", "b", "c", "d", "e"])
        r.step(1)
        XCTAssertEqual(ids(r), ["b", "c", "d", "e", "-"])
        r.step(-1)
        XCTAssertEqual(ids(r), ["a", "b", "c", "d", "e"])
        XCTAssertEqual(r.position, 0)
        r.move(to: t("z"))
        XCTAssertEqual(ids(r), ["b", "c", "z", "-", "-"])
    }

    func testGoingBackToAnUnknownSong() {
        var r = Reel()
        r.move(to: t("c"))
        r.move(to: t("b"), skipped: -1)
        XCTAssertEqual(ids(r), ["-", "-", "b", "c", "-"])
        XCTAssertEqual(r.position, -1)
    }

    func testWrongGuessIsSwappedOut() {
        var r = Reel()
        r.move(to: t("a"))
        r.next = [t("b"), t("x")]
        r.step(1)
        r.move(to: t("q"), skipped: 1, guessed: true)
        XCTAssertEqual(ids(r), ["-", "a", "q", "-", "-"])
    }

    func testTwoFingersStepOncePerSwipe() {
        var g = MusicGesture()
        XCTAssertNil(g.feed([CGPoint(x: 0.6, y: 0.4), CGPoint(x: 0.7, y: 0.4)]))
        XCTAssertEqual(g.feed([CGPoint(x: 0.4, y: 0.4), CGPoint(x: 0.5, y: 0.4)]), 1)
        XCTAssertNil(g.feed([CGPoint(x: 0.2, y: 0.4), CGPoint(x: 0.3, y: 0.4)]))
        XCTAssertNil(g.feed([CGPoint(x: 0.3, y: 0.4)]))   // one finger left: no hold
        XCTAssertFalse(g.hold())
        XCTAssertNil(g.feed([]))
        XCTAssertFalse(g.claimed)
    }

    func testHoldNeedsAStillFinger() {
        var still = MusicGesture(), drawing = MusicGesture()
        _ = still.feed([CGPoint(x: 0.5, y: 0.4)])
        XCTAssertTrue(still.hold())
        _ = drawing.feed([CGPoint(x: 0.3, y: 0.4)])
        _ = drawing.feed([CGPoint(x: 0.5, y: 0.4)])
        _ = drawing.feed([CGPoint(x: 0.5, y: 0.4)])
        XCTAssertFalse(drawing.hold())
    }

    func testPKCEChallenge() async {
        // The example from RFC 7636, appendix B.
        let challenge = await SpotifyWeb.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        XCTAssertEqual(challenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testQueueDecodes() throws {
        let json = #"{"currently_playing":null,"queue":[{"uri":"u","name":"n","artists":[{"name":"x"}],"album":{"images":[{"url":"https://i.scdn.co/a"}]}},{"uri":"e","name":"ep","images":[]}]}"#
        let q = try SpotifyWeb.decoder.decode(SpotifyWeb.Queue.self, from: Data(json.utf8))
        XCTAssertEqual(q.queue.map(\.uri), ["u", "e"])
    }

    func testSpotifyPermissionVerdict() {
        XCTAssertNil(Music.verdict(status: 0, errors: ""))
        XCTAssertTrue(Music.verdict(status: 1, errors: "execution error: Not authorised to send Apple events to Spotify. (-1743)")!.contains("Automation"))
        XCTAssertTrue(Music.verdict(status: 15, errors: "")!.contains("did not answer"))
    }

    func testVerticalSwipeStepsOnlyWhereAsked() {
        let start = [CGPoint(x: 0.4, y: 0.4), CGPoint(x: 0.5, y: 0.4)]
        let up = [CGPoint(x: 0.4, y: 0.6), CGPoint(x: 0.5, y: 0.6)]
        var cards = MusicGesture(), back = MusicGesture(), music = MusicGesture()
        _ = cards.feed(start, vertical: true)
        XCTAssertEqual(cards.feed(up, vertical: true), 1)
        _ = back.feed(up, vertical: true)
        XCTAssertEqual(back.feed(start, vertical: true), -1)
        _ = music.feed(start)
        XCTAssertNil(music.feed(up))
    }
}
