import XCTest
@testable import CU2Protocol

final class MessageParsingTests: XCTestCase {
    func testParsesResponses() throws {
        guard case .response(let a) = try Message.parse(line: "{\"v\":1,\"id\":\"7\",\"status\":\"accepted\"}") else { return XCTFail() }
        XCTAssertEqual(a.id, "7"); XCTAssertEqual(a.status, .accepted); XCTAssertFalse(a.isTerminal)

        let pingLine = "{\"v\":1,\"id\":\"1\",\"status\":\"completed\",\"proto\":1,\"fw\":\"0.1.0\",\"board\":\"waveshare_rp2040_zero\",\"serial\":\"E6614C311B4A7A2B\"}"
        guard case .response(let p) = try Message.parse(line: pingLine) else { return XCTFail() }
        XCTAssertEqual(p.status, .completed)
        XCTAssertEqual(p.info, ["proto": "1", "fw": "0.1.0", "board": "waveshare_rp2040_zero", "serial": "E6614C311B4A7A2B"])

        guard case .response(let e) = try Message.parse(line: "{\"v\":1,\"id\":null,\"status\":\"error\",\"code\":\"line_too_long\",\"message\":\"m\"}") else { return XCTFail() }
        XCTAssertNil(e.id); XCTAssertEqual(e.status, .error); XCTAssertEqual(e.code, "line_too_long"); XCTAssertEqual(e.message, "m")
    }

    func testParsesEventsAndIgnoresUnknownFields() throws {
        guard case .event(let ev) = try Message.parse(line: "{\"v\":1,\"event\":\"ready\",\"proto\":1,\"fw\":\"0.1.0\",\"future\":[1,2]}") else { return XCTFail() }
        XCTAssertEqual(ev.name, "ready")
        XCTAssertEqual(ev.info["proto"], "1")
        XCTAssertNil(ev.info["future"])
    }

    func testRejectsBadLines() {
        XCTAssertThrowsError(try Message.parse(line: "not json"))
        XCTAssertThrowsError(try Message.parse(line: "[1,2]"))
        XCTAssertThrowsError(try Message.parse(line: "{\"v\":2,\"id\":\"1\",\"status\":\"accepted\"}"))
        XCTAssertThrowsError(try Message.parse(line: "{\"v\":1,\"id\":\"1\"}"))
        XCTAssertThrowsError(try Message.parse(line: "{\"v\":1,\"id\":\"1\",\"status\":\"maybe\"}"))
    }

    func testLineFramerHandlesSplitsAndOverflow() {
        var f = LineFramer()
        XCTAssertEqual(f.push(Data("{\"a\":1}\r\n{\"b\"".utf8)), ["{\"a\":1}"])
        XCTAssertEqual(f.push(Data(":2}\n\n{\"c\":3}\n".utf8)), ["{\"b\":2}", "{\"c\":3}"])
        let huge = Data(repeating: UInt8(ascii: "x"), count: CU2Protocol.lineMax + 50) + Data("\nok\n".utf8)
        XCTAssertEqual(f.push(huge), ["ok"])
        XCTAssertEqual(f.droppedLines, 1)
    }

    func testIDGeneratorProducesValidUniqueIDs() {
        var g = CommandIDGenerator()
        var seen = Set<String>()
        for _ in 0..<100 {
            let id = g.next()
            XCTAssertTrue(Command.isValidID(id), id)
            XCTAssertTrue(seen.insert(id).inserted)
        }
    }
}
