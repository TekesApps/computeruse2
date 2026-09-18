import XCTest
@testable import HIDKeyboard

final class KeyboardReportTests: XCTestCase {
    func testHelloHasReleaseBetweenRepeatedLetters() throws {
        let reports = try KeyboardReport.encode("hello")
        XCTAssertEqual(reports.count, 10)
        XCTAssertEqual(stride(from:0,to:10,by:2).map { reports[$0][2] }, [0x0B,0x08,0x0F,0x0F,0x12])
        for i in stride(from:1,to:10,by:2) { XCTAssertEqual(reports[i], KeyboardReport.released) }
        XCTAssertTrue(reports.allSatisfy { $0.count == 8 })
    }
    func testModifiersAndDigitsUseUSLayout() throws {
        let reports = try KeyboardReport.encode("A0!?")
        XCTAssertEqual(reports[0],Data([2,0,4,0,0,0,0,0]))
        XCTAssertEqual(reports[2][2],39)
        XCTAssertEqual(reports[4],Data([2,0,30,0,0,0,0,0]))
        XCTAssertEqual(reports[6],Data([2,0,56,0,0,0,0,0]))
    }
    func testUnsupportedTextIsRejectedAsWholeBatch() {
        XCTAssertThrowsError(try KeyboardReport.encode("hello你好"))
        XCTAssertThrowsError(try KeyboardReport.encode("hello\n"))
        XCTAssertThrowsError(try KeyboardReport.encode("🙂"))
    }
}
