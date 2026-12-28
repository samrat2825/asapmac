import SwiftUI
import XCTest
@testable import ASAP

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
        XCTAssertNil(reading.cores)   // no CORES line: the rest still reads

        let counted = try ServerClient.parseSSH("""
        CPU1 cpu 100 0 20 850 30 0 0 0 0 0
        CPU2 cpu 120 0 25 925 30 0 0 0 0 0
        MemTotal: 1024000
        MemAvailable: 512000
        CORES 8
        DISK /dev/sda1 100000 25000 75000 25% /
        """)
        XCTAssertEqual(counted.cores, 8)
    }

    func testMissingAndInvalidMetricsRejected() {
        XCTAssertThrowsError(try ServerClient.parseSSH("CPU1 cpu 1 2"))
        XCTAssertThrowsError(try ServerReading(cpu: .nan, memoryUsed: 1, memoryTotal: 2, diskUsed: 1, diskTotal: 2))
    }

    func testAliasesComeFromHostLinesOnly() {
        let config = """
        # Host commented
        Host *
          ServerAliveInterval 60
        Host web db-1 !old *.internal
          HostName 203.0.113.10
        host=api # the api box
        Host web
        Match host foo
        """
        XCTAssertEqual(ServerProfile.sshAliases(config), ["web", "db-1", "api"])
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

    func testAddressAndUsernameFields() throws {
        var p = ServerProfile()
        p.user = "ubuntu"
        XCTAssertThrowsError(try p.validate())   // no address yet
        p.address = "203.0.113.10"
        XCTAssertEqual(p.destination, "ubuntu@203.0.113.10")
        XCTAssertEqual(p.title, "203.0.113.10")
        p.address = "root@example.com"           // pasted whole
        XCTAssertEqual(p.user, "root")
        p.user = ""
        XCTAssertEqual(p.destination, "example.com")
        try p.validate()                         // a name is optional
        XCTAssertEqual(try JSONDecoder().decode(ServerProfile.self, from: JSONEncoder().encode(p)), p)
    }

    func testSSHFailuresFromRealMessages() {
        let cases: [(String, SSHFailure)] = [
            ("ssh: Could not resolve hostname nope.invalid: nodename nor servname provided, or not known", .unresolved),
            ("ssh: connect to host 192.0.2.1 port 22: Operation timed out", .timedOut),
            ("ssh: connect to host 127.0.0.1 port 1: Connection refused", .refused),
            ("No ED25519 host key is known for github.com and you have requested strict checking.\nHost key verification failed.", .unknownKey),
            ("git@github.com: Permission denied (publickey).", .denied),
            ("@    WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!     @\nHost key verification failed.", .changedKey),
            ("something else\n", .other("something else")),
        ]
        for (text, expected) in cases { XCTAssertEqual(SSHFailure(stderr: text), expected, text) }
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

    /// The panel is sized by `height(_:)`, so the card's own layout has to add up to it.
    @MainActor func testCardFitsItsPanel() {
        for count in 1...4 {
            let profiles = (1...count).map { ServerProfile(name: "s\($0)") }
            let card = NSHostingView(rootView: ServerCard(profiles: profiles, status: [:], refresh: {}).frame(width: ServerCard.width).fixedSize())
            XCTAssertEqual(card.fittingSize.height, ServerCard.height(count), accuracy: 0.5, "\(count) servers")
        }
    }

    func testShelfAndActionCoding() throws {
        XCTAssertTrue(Layout.builtIn.contains(.serverMonitor))
        XCTAssertEqual(try JSONDecoder().decode(ActionSpec.self, from: JSONEncoder().encode(ActionSpec.serverMonitor)), .serverMonitor)
    }
}
