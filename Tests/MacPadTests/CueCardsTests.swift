import XCTest
@testable import MacPad

final class CueCardsTests: XCTestCase {
    func testEmptyDeckHasOneSafePage() {
        XCTAssertEqual(CueCards.pages(" \n---\n\n---"), [""])
    }

    func testOnlyStandaloneDividersSplitCards() {
        XCTAssertEqual(CueCards.pages("Intro --- demo\r\n  --- \r\nQ&A\nThank you\n---"), ["Intro --- demo", "Q&A\nThank you"])
    }

    func testAddEditAndRemove() {
        var text = CueCards.saving("Intro", at: nil, in: "")
        text = CueCards.saving("Demo", at: nil, in: text)
        text = CueCards.saving("  ", at: nil, in: text)
        XCTAssertEqual(CueCards.pages(text), ["Intro", "Demo"])
        text = CueCards.saving("Hello", at: 0, in: text)
        XCTAssertEqual(CueCards.pages(CueCards.removing(1, from: text)), ["Hello"])
    }

    func testNotesActionRoundTrip() throws {
        let encoded = try JSONEncoder().encode(ActionSpec.presenterNotes)
        XCTAssertEqual(try JSONDecoder().decode(ActionSpec.self, from: encoded), .presenterNotes)
    }
}
