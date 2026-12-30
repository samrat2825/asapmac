import XCTest
@testable import ASAP

final class HoldComboTests: XCTestCase {
    func testAllKeysMustBeDown() {
        let combo = HoldCombo(keys: [.rightCommand, .rightOption])
        XCTAssertFalse(combo.isHeld(CGEventFlags(rawValue: 0x10)))
        XCTAssertFalse(combo.isHeld(CGEventFlags(rawValue: 0x10 | 0x20)))   // left ⌥ is not right ⌥
        XCTAssertTrue(combo.isHeld(CGEventFlags(rawValue: 0x10 | 0x40)))
    }

    func testReadsTheOldSingleKey() throws {
        let old = try JSONDecoder().decode([HoldCombo].self, from: Data(#"["leftShift"]"#.utf8))
        XCTAssertEqual(old, [HoldCombo(keys: [.leftShift])])
        XCTAssertEqual(String(decoding: try JSONEncoder().encode(old), as: UTF8.self), #"["leftShift"]"#)
        let three = [HoldCombo(keys: [.function, .leftControl, .leftOption])]
        XCTAssertEqual(try JSONDecoder().decode([HoldCombo].self, from: JSONEncoder().encode(three)), three)
    }

    func testTheLongerComboWins() {
        let pad = HoldCombo.standard, gesture = HoldCombo.gestureStandard
        func mode(_ raw: UInt64) -> HoldMode { HoldMode.of(CGEventFlags(rawValue: raw), pad: pad, gesture: gesture) }
        XCTAssertEqual(mode(0), .none)
        XCTAssertEqual(mode(0x10), .pad)
        XCTAssertEqual(mode(0x10 | 0x40), .gesture)
        XCTAssertEqual(mode(0x40), .none)
        XCTAssertEqual(HoldMode.of(CGEventFlags(rawValue: 0x20), pad: pad, gesture: HoldCombo(keys: [.leftOption])), .gesture)
    }

    func testOldConfigHasTheStandardGestureKeys() throws {
        var saved = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Config())) as? [String: Any])
        saved["gestureKey"] = nil
        let config = try JSONDecoder().decode(Config.self, from: JSONSerialization.data(withJSONObject: saved))
        XCTAssertEqual(config.gestureCombo, .gestureStandard)
    }
}
