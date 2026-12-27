import AppKit
import XCTest
@testable import MacPad

final class ScreenColorsTests: XCTestCase {
    func testSRGB() throws {
        let color = try XCTUnwrap(SampledRGB(NSColor(srgbRed: 0, green: 0.5, blue: 1, alpha: 1)))
        XCTAssertEqual(color.hex, "#0080FF")
        XCTAssertEqual(color.css, "rgb(0, 128, 255)")
    }

    func testShelf() {
        XCTAssertTrue(Layout.builtIn.contains(.pickColor))
        XCTAssertEqual(ActionSpec.pickColor.symbol, "eyedropper")
    }
}
