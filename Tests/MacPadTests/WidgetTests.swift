import XCTest
@testable import MacPad

final class WidgetTests: XCTestCase {
    func testReadingNeedsAValueOrPoints() {
        func parse(_ json: String) -> Widgets.Reading? { Widgets.parse(Data(json.utf8)) }
        XCTAssertEqual(parse(#"{"title":"CPU","points":[1,2.5]}"#), Widgets.Reading(title: "CPU", value: "2.5", detail: nil, points: [1, 2.5]))
        XCTAssertEqual(parse(#"{"value":42}"#)?.value, "42")
        XCTAssertNil(parse(#"{"title":"empty","points":[]}"#))
        XCTAssertNil(parse("not json"))
    }

    func testRunsWithinItsLimits() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func run(_ name: String, _ body: String) -> Widgets.Output? {
            let file = folder.appending(path: name)
            try? Data("#!/bin/sh\n\(body)\n".utf8).write(to: file)
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            let done = expectation(description: name)
            var output: Widgets.Output?
            XCTAssertNotNil(Widgets.run(file, timeout: 1, limit: 100) { output = $1; done.fulfill() })
            wait(for: [done], timeout: 5)
            return output
        }
        XCTAssertEqual(run("ok", "echo hi"), .ok(Data("hi\n".utf8)))
        XCTAssertEqual(run("fails", "exit 3"), .failed("Exited with code 3"))
        XCTAssertEqual(run("slow", "sleep 30"), .failed("Took too long"))
        XCTAssertEqual(run("loud", "yes"), .failed("Printed too much"))
        try Data().write(to: folder.appending(path: "notes.txt"))   // not executable: not a widget
        XCTAssertEqual(Widgets.list(in: folder), ["fails", "loud", "ok", "slow"])
    }
}
