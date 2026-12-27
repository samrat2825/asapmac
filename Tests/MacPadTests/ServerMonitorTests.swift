import XCTest
@testable import MacPad

final class ServerMonitorTests: XCTestCase {
    func testLinuxReading() throws {
        let reading = try ServerClient.parseSSH("""
        CPU1 cpu 100 0 20 850 30 0 0 0 0 0
        CPU2 cpu 120 0 25 925 30 0 0 0 0 0
        MemTotal: 1024000
        MemAvailable: 512000
        DISK /dev/sda1 100000 25000 75000 25% /
        """)
        XCTAssertEqual(reading.cpu, 25, accuracy: 0.001)
        XCTAssertEqual(reading.memoryPercent, 50)
        XCTAssertEqual(reading.diskPercent, 25)
    }

    func testMissingAndInvalidMetricsRejected() {
        XCTAssertThrowsError(try ServerClient.parseSSH("CPU1 cpu 1 2"))
        XCTAssertThrowsError(try ServerReading(cpu: .nan, memoryUsed: 1, memoryTotal: 2, diskUsed: 1, diskTotal: 2))
    }

    func testSSHValidationAndArgs() throws {
        var p = ServerProfile(name: "Cloud", destination: "ubuntu@example.com", port: 2222)
        try p.validate()
        let args = ServerClient.sshArguments(p)
        XCTAssertTrue(args.contains("StrictHostKeyChecking=yes"))
        XCTAssertTrue(args.contains("BatchMode=yes"))
        XCTAssertEqual(args.dropLast().last, p.destination)
        p.destination = "-oProxyCommand=bad"
        XCTAssertThrowsError(try p.validate())
    }

    func testPrometheusQueryAndAuthValidation() throws {
        var p = ServerProfile(name: "Cloud", source: .prometheus, endpoint: "https://example.com/prom", instance: "node:9100", job: "linux")
        try p.validate(token: "test")
        let query = "up{\(ServerClient.selector(p))}"
        let url = try ServerClient.queryURL(p, query)
        XCTAssertEqual(url.path, "/prom/api/v1/query")
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, query)
        XCTAssertEqual(ServerClient.quotedLabel("a\"b\\c"), "\"a\\\"b\\\\c\"")
        p.endpoint = "http://example.com"
        XCTAssertThrowsError(try p.validate(token: "test"))
        try p.validate()
    }

    func testPrometheusVectorParser() throws {
        func data(_ list: String) -> Data {
            Data("{\"status\":\"success\",\"data\":{\"resultType\":\"vector\",\"result\":[\(list)]}}".utf8)
        }
        let sample = "{\"metric\":{},\"value\":[123,\"42.5\"]}"
        XCTAssertEqual(try ServerClient.parsePrometheus(data(sample)), 42.5)
        XCTAssertThrowsError(try ServerClient.parsePrometheus(data("")))
        XCTAssertThrowsError(try ServerClient.parsePrometheus(data(sample + "," + sample)))
        XCTAssertThrowsError(try ServerClient.parsePrometheus(data(sample.replacingOccurrences(of: "42.5", with: "NaN"))))
    }

    func testShelfAndActionCoding() throws {
        XCTAssertTrue(Layout.builtIn.contains(.serverMonitor))
        XCTAssertEqual(try JSONDecoder().decode(ActionSpec.self, from: JSONEncoder().encode(ActionSpec.serverMonitor)), .serverMonitor)
    }
}
