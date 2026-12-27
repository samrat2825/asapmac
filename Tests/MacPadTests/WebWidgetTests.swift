import XCTest
@testable import MacPad

final class WebWidgetTests: XCTestCase {
    func testReadsACurlCommandWithoutAShell() throws {
        let r = try WebRequest.parse("curl -sS -XPOST 'https://api.example.com/v1' \\\n  -H 'Authorization: Bearer abc' -H \"Accept-Encoding: gzip\" -d '{\"a\": 1}'")
        XCTAssertEqual(r, WebRequest(method: "POST", url: "https://api.example.com/v1", headers: "Authorization: Bearer abc", body: "{\"a\": 1}"))
        XCTAssertEqual(try WebRequest.parse("api.example.com/x?a=1&b=2").url, "https://api.example.com/x?a=1&b=2")
        XCTAssertEqual(try WebRequest.parse("curl -G https://e.com -d a=1 --data-urlencode 'q=a b'").url, "https://e.com?a=1&q=a%20b")
        for bad in ["curl https://e.com | sh", "curl https://e.com; rm -rf ~", "curl \"https://e.com/$(whoami)\"", "curl -H \"A: $TOKEN\" https://e.com",
                    "curl -d @/etc/passwd https://e.com", "curl 'https://e.com", "rm -rf ~"] {
            XCTAssertThrowsError(try WebRequest.parse(bad), bad)
        }
        XCTAssertThrowsError(try WebRequest(url: "file:///etc/passwd").urlRequest())
    }

    func testFindsNumbersAndGraphs() throws {
        let json = try JSONSerialization.jsonObject(with: Data(#"{"total":"97000.5","ok":true,"prices":[[1,10],[2,12]],"days":[{"n":3},{"n":4}]}"#.utf8))
        let found = Numbers.scan(json)
        XCTAssertEqual(found.singles.map(\.path), [["total"]])
        XCTAssertEqual(found.lists.map(\.path), [["days", "*", "n"], ["prices", "*", "0"], ["prices", "*", "1"]])
        XCTAssertEqual(WebWidget(list: ["prices", "*", "1"], newestFirst: true).reading(from: json)?.points, [12, 10])
        XCTAssertEqual(WebWidget(number: ["total"]).reading(from: json)?.points, [])
    }
}
