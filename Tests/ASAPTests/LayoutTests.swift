import XCTest
@testable import ASAP

final class LayoutTests: XCTestCase {
    let zones = Layout.zones(buttons: [.previous, .playPause, .next, .screenDraw])

    func testFourParts() {
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.05, y: 0.5))].title, "Brightness")
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.95, y: 0.5))].title, "Volume")
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.2, y: 0.65))].title, "Previous")
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.4, y: 0.65))].title, "Play / Pause")
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.6, y: 0.65))].title, "Next")
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.8, y: 0.75))].title, "Draw")
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.5, y: 0.4))].kind, .pad)
    }

    func testButtonRowScales() {
        let one = Layout.zones(buttons: [.copy])
        XCTAssertEqual(one[Layout.zone(in: one, at: CGPoint(x: 0.5, y: 0.65))].title, "Copy")
        let eight = Layout.zones(buttons: Array(repeating: .copy, count: 8))
        XCTAssertEqual(eight.count, 2 + 6 + 4 + 1)   // 4 to a page, under the shelf of 6
    }

    func testPages() {
        let six: [ActionSpec] = [.copy, .paste, .undo, .redo, .next, .previous]
        XCTAssertEqual(Layout.pages(six.count), 2)
        XCTAssertEqual(Layout.zones(buttons: six, page: 1).count, 2 + 6 + 2 + 1)
    }

    func testSliderValue() {
        XCTAssertEqual(Layout.sliderValue(in: zones, at: CGPoint(x: 0.05, y: Layout.shelfY / 2), zone: 0), 0.5, accuracy: 0.001)
        XCTAssertEqual(Layout.sliderValue(in: zones, at: CGPoint(x: 0.05, y: -1), zone: 0), 0)
        XCTAssertEqual(Layout.sliderValue(in: zones, at: CGPoint(x: 0.95, y: Layout.shelfY), zone: 1), 1)
    }

    func testShelfIsAboveTheLayoutsButtons() {
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.05, y: 0.95))].title, "Timer")
        XCTAssertEqual(zones[Layout.zone(in: zones, at: CGPoint(x: 0.99, y: 0.95))].title, "Screenshot")
    }

    func testTileIDsAreUnique() {   // the pad tells tiles apart by them
        for scroll in [0, 150, Layout.maxShelfScroll] {
            let ids = Layout.zones(buttons: Layout.row, shelfScroll: scroll).map(\.id)
            XCTAssertEqual(Set(ids).count, ids.count)
        }
    }

    func testTimerListRows() {
        XCTAssertEqual(Layout.timerChoice(at: CGPoint(x: 0.2, y: 0.9), custom: 30), .start(15))
        XCTAssertEqual(Layout.timerChoice(at: CGPoint(x: 0.2, y: 0.4), custom: 30), .start(40))
        XCTAssertEqual(Layout.timerChoice(at: CGPoint(x: 0.1, y: 0.1), custom: 30), .less)
        XCTAssertEqual(Layout.timerChoice(at: CGPoint(x: 0.25, y: 0.1), custom: 30), .start(30))
        XCTAssertEqual(Layout.timerChoice(at: CGPoint(x: 0.4, y: 0.1), custom: 30), .more)
        XCTAssertNil(Layout.timerChoice(at: CGPoint(x: 0.7, y: 0.5), custom: 30))
    }

    func testCountdownPausesAndEnds() {
        let t0 = Date(timeIntervalSince1970: 0)
        var c = Countdown(length: 60, now: t0)
        XCTAssertEqual(c.remaining(at: t0 + 10), 50)
        c.togglePause(at: t0 + 10)
        XCTAssertEqual(c.remaining(at: t0 + 100), 50)
        c.togglePause(at: t0 + 100)
        XCTAssertEqual(c.remaining(at: t0 + 140), 10)
        XCTAssertEqual(c.remaining(at: t0 + 999), 0)
        XCTAssertEqual(Countdown.text(791.4), "13:12")
        XCTAssertEqual(Countdown.text(3900), "1:05:00")
    }
}
