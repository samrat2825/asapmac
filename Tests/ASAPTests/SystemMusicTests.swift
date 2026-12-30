import XCTest
@testable import ASAP

final class SystemMusicTests: XCTestCase {
    func testTwoFingerTapOnly() {
        var g = MusicSwipe()
        let a = [CGPoint(x: 0.4, y: 0.3), CGPoint(x: 0.5, y: 0.3)]
        XCTAssertFalse(g.feed(a, time: 0))
        XCTAssertFalse(g.feed([a[0]], time: 0.1))
        XCTAssertTrue(g.feed([], time: 0.2))
        _ = g.feed(a, time: 1)
        XCTAssertFalse(g.feed([], time: 2))   // held too long
        _ = g.feed(a, time: 3)
        _ = g.feed(a.map { CGPoint(x: $0.x + 0.1, y: $0.y) }, time: 3.1)   // moved: a scroll
        XCTAssertFalse(g.feed([], time: 3.2))
    }

    func testDoubleTapNeedsTwoQuickTouchesOnOneButton() {
        var g = DoubleTap()
        XCTAssertFalse(g.lift(.next, held: 0.1, travel: 0, time: 0))
        XCTAssertTrue(g.lift(.next, held: 0.1, travel: 0, time: 0.2))
        XCTAssertFalse(g.lift(.next, held: 0.1, travel: 0, time: 0.3))        // a third tap starts over
        XCTAssertFalse(g.lift(.previous, held: 0.1, travel: 0, time: 0.4))    // another button
        XCTAssertFalse(g.lift(.previous, held: 0.1, travel: 0, time: 1))      // too late
        XCTAssertFalse(g.lift(.previous, held: 0.5, travel: 0, time: 1.1))    // a rest, not a tap
        XCTAssertFalse(g.lift(.previous, held: 0.1, travel: 0, time: 1.2))
        XCTAssertFalse(g.lift(.previous, held: 0.1, travel: 0.1, time: 1.3))  // a slide
    }

    func testTwoFingerSwipesKnowTheirWay() {
        let a = [CGPoint(x: 0.4, y: 0.5), CGPoint(x: 0.5, y: 0.5)]
        for (way, dx, dy) in [(SwipeWay.up, 0.0, 0.2), (.down, 0, -0.2), (.left, -0.2, 0), (.right, 0.2, 0)] {
            var g = FingerSwipe()
            XCTAssertNil(g.feed(a))
            XCTAssertNil(g.feed(a.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }))
            XCTAssertNil(g.feed([a[0]]))
            XCTAssertEqual(g.feed([]), way)
        }
        var three = FingerSwipe()
        _ = three.feed(a)
        _ = three.feed(a + a)
        _ = three.feed(a.map { CGPoint(x: $0.x, y: $0.y + 0.2) })
        XCTAssertNil(three.feed([]))
        var one = FingerSwipe()
        _ = one.feed([a[0]])
        XCTAssertFalse(one.claimed)
    }

    func testGesturesSavedBeforeSwipesStillLoad() throws {
        let old = #"{"id":"00000000-0000-0000-0000-000000000000","name":"Z","action":{"undo":{}},"samples":[]}"#
        XCTAssertNil(try JSONDecoder().decode(Gesture.self, from: Data(old.utf8)).swipe)
    }

    func testPlayback() throws {
        func parse(_ json: String) throws -> PlaybackEvent.Item {
            try JSONDecoder().decode(PlaybackEvent.self, from: Data(json.utf8)).payload
        }
        let item = try parse(#"{"payload":{"title":"Song","artist":"Artist","playing":false,"artworkData":"YQ=="}}"#)
        XCTAssertEqual(item.track?.title, "Song")
        XCTAssertEqual(item.playing, false)
        XCTAssertEqual(item.artworkData, Data([97]))
        XCTAssertNil(try parse(#"{"payload":{}}"#).track)
        XCTAssertNil(try parse(#"{"payload":{"title":"Clip","mediaType":"Video"}}"#).track)
    }
}
