import XCTest
@testable import CU2Protocol

final class CommandEncodingTests: XCTestCase {
    func testEncodesHandoffExamples() throws {
        XCTAssertEqual(try Command(id: "1", body: .ping).encodedLine(), "{\"v\":1,\"id\":\"1\",\"op\":\"ping\"}\n")
        XCTAssertEqual(try Command(id: "2", body: .key(.enter, modifiers: [])).encodedLine(),
                       "{\"v\":1,\"id\":\"2\",\"op\":\"key\",\"key\":\"ENTER\"}\n")
        XCTAssertEqual(try Command(id: "3", body: .hotkey(KeyName("V")!, modifiers: [.gui])).encodedLine(),
                       "{\"v\":1,\"id\":\"3\",\"op\":\"hotkey\",\"key\":\"V\",\"modifiers\":[\"GUI\"]}\n")
        XCTAssertEqual(try Command(id: "4", body: .mouseMove(dx: 20, dy: -10)).encodedLine(),
                       "{\"v\":1,\"id\":\"4\",\"op\":\"mouse_move\",\"dx\":20,\"dy\":-10}\n")
        XCTAssertEqual(try Command(id: "5", body: .mouseClick(.left, count: 1)).encodedLine(),
                       "{\"v\":1,\"id\":\"5\",\"op\":\"mouse_click\",\"button\":\"left\"}\n")
        XCTAssertEqual(try Command(id: "5b", body: .mouseClick(.right, count: 2)).encodedLine(),
                       "{\"v\":1,\"id\":\"5b\",\"op\":\"mouse_click\",\"button\":\"right\",\"count\":2}\n")
        XCTAssertEqual(try Command(id: "6", body: .mouseScroll(dx: 0, dy: -1)).encodedLine(),
                       "{\"v\":1,\"id\":\"6\",\"op\":\"mouse_scroll\",\"dx\":0,\"dy\":-1}\n")
        XCTAssertEqual(try Command(id: "7", body: .releaseAll).encodedLine(), "{\"v\":1,\"id\":\"7\",\"op\":\"release_all\"}\n")
        XCTAssertEqual(try Command(id: "8", body: .type([KeyPress(modifier: 0, keycode: 11), KeyPress(modifier: 2, keycode: 4)])).encodedLine(),
                       "{\"v\":1,\"id\":\"8\",\"op\":\"type\",\"keys\":[[0,11],[2,4]]}\n")
    }

    func testTextToKeyPressesUsesHIDKeyboardMapping() throws {
        let presses = try KeyPress.presses(for: "Hi 1!")
        XCTAssertEqual(presses, [
            KeyPress(modifier: 2, keycode: 0x0B), KeyPress(modifier: 0, keycode: 0x0C),
            KeyPress(modifier: 0, keycode: 0x2C), KeyPress(modifier: 0, keycode: 0x1E), KeyPress(modifier: 2, keycode: 0x1E),
        ])
        XCTAssertThrowsError(try KeyPress.presses(for: "你好"))
        XCTAssertThrowsError(try KeyPress.presses(for: "a\n"))
    }

    func testValidationRejectsOutOfRange() {
        XCTAssertThrowsError(try Command(id: "", body: .ping))
        XCTAssertThrowsError(try Command(id: "a b", body: .ping))
        XCTAssertThrowsError(try Command(id: String(repeating: "x", count: 33), body: .ping))
        XCTAssertThrowsError(try Command(id: "q\"", body: .ping))
        XCTAssertThrowsError(try Command(id: "1", body: .hotkey(.enter, modifiers: [])))
        XCTAssertThrowsError(try Command(id: "1", body: .type([])))
        XCTAssertThrowsError(try Command(id: "1", body: .type(Array(repeating: KeyPress(modifier: 0, keycode: 4), count: 65))))
        XCTAssertThrowsError(try Command(id: "1", body: .type([KeyPress(modifier: 0, keycode: 0)])))
        XCTAssertThrowsError(try Command(id: "1", body: .mouseMove(dx: 4097, dy: 0)))
        XCTAssertThrowsError(try Command(id: "1", body: .mouseClick(.left, count: 0)))
        XCTAssertThrowsError(try Command(id: "1", body: .mouseClick(.left, count: 4)))
        XCTAssertThrowsError(try Command(id: "1", body: .mouseScroll(dx: 0, dy: 0)))
        XCTAssertThrowsError(try Command(id: "1", body: .mouseScroll(dx: 0, dy: 1025)))
        XCTAssertNoThrow(try Command(id: "1", body: .mouseMove(dx: -4096, dy: 4096)))
    }

    func testKeyNamesMatchFirmwareTable() {
        XCTAssertEqual(KeyName("enter")?.usage, 0x28)
        XCTAssertEqual(KeyName("Return")?.rawValue, "ENTER")
        XCTAssertEqual(KeyName("a")?.usage, 0x04)
        XCTAssertEqual(KeyName("Z")?.usage, 0x1D)
        XCTAssertEqual(KeyName("1")?.usage, 0x1E)
        XCTAssertEqual(KeyName("0")?.usage, 0x27)
        XCTAssertEqual(KeyName("F12")?.usage, 0x45)
        XCTAssertEqual(KeyName("pagedown")?.usage, 0x4E)
        XCTAssertNil(KeyName("F13"))
        XCTAssertNil(KeyName("?"))
        XCTAssertEqual(Modifier(name: "cmd"), .gui)
        XCTAssertEqual(Modifier(name: "option"), .alt)
        XCTAssertEqual(Modifier(name: "RGUI")?.mask, 0x80)
        XCTAssertNil(Modifier(name: "hyper"))
    }

    func testEstimatedMillisecondsMatchesFirmwareTiming() {
        XCTAssertEqual(CommandBody.hotkey(.enter, modifiers: [.gui]).estimatedMilliseconds, 40)
        XCTAssertEqual(CommandBody.type(Array(repeating: KeyPress(modifier: 0, keycode: 4), count: 10)).estimatedMilliseconds, 240)
        XCTAssertEqual(CommandBody.mouseMove(dx: 300, dy: -130).estimatedMilliseconds, 600)
        XCTAssertEqual(CommandBody.mouseClick(.left, count: 2).estimatedMilliseconds, 140)
        XCTAssertEqual(CommandBody.ping.estimatedMilliseconds, 0)
    }
}
