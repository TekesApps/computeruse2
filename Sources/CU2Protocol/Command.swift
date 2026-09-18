import Foundation
import HIDKeyboard

/// 协议常量，与 docs/cu2-protocol.md 一致。
public enum CU2Protocol {
    public static let version = 1
    public static let lineMax = 1024
    public static let idMax = 32
    public static let typeMax = 64
    public static let moveMax = 4096
    public static let scrollMax = 1024
    public static let clickMax = 3
    public static let queueDepth = 8
}

/// `type` 指令中的一次按键：修饰键掩码 + HID 用量 ID。
public struct KeyPress: Equatable, Sendable {
    public var modifier: UInt8
    public var keycode: UInt8
    public init(modifier: UInt8, keycode: UInt8) {
        self.modifier = modifier
        self.keycode = keycode
    }

    /// 用 `HIDKeyboard.KeyboardReport` 的 US 布局映射把文本转成按键序列。不含换行；换行由上层拆成 ENTER。
    public static func presses(for text: String) throws -> [KeyPress] {
        let reports = try KeyboardReport.encode(text)
        return stride(from: 0, to: reports.count, by: 2).map { KeyPress(modifier: reports[$0][0], keycode: reports[$0][2]) }
    }
}

public enum CommandError: LocalizedError, Equatable {
    case invalidID(String)
    case emptyModifiers
    case tooManyKeys(Int)
    case emptyKeys
    case keyOutOfRange
    case outOfRange(field: String, value: Int, limit: Int)
    case zeroScroll
    case badCount(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidID(let id): return "非法指令 ID：\(id)（1–32 个可打印 ASCII，不含引号和反斜杠）"
        case .emptyModifiers: return "hotkey 至少需要一个修饰键"
        case .tooManyKeys(let n): return "type 一次最多 \(CU2Protocol.typeMax) 个按键，当前 \(n)"
        case .emptyKeys: return "type 至少需要一个按键"
        case .keyOutOfRange: return "keycode 必须在 1–231"
        case .outOfRange(let f, let v, let l): return "\(f)=\(v) 超出 ±\(l)"
        case .zeroScroll: return "mouse_scroll 需要非零 dx 或 dy"
        case .badCount(let n): return "count 必须在 1–\(CU2Protocol.clickMax)，当前 \(n)"
        }
    }
}

/// 指令体。
public enum CommandBody: Equatable, Sendable {
    case ping
    case key(KeyName, modifiers: [Modifier])
    case hotkey(KeyName, modifiers: [Modifier])
    case type([KeyPress])
    case mouseMove(dx: Int, dy: Int)
    case mouseClick(MouseButton, count: Int)
    case mouseDown(MouseButton)
    case mouseUp(MouseButton)
    case mouseScroll(dx: Int, dy: Int)
    case releaseAll

    public var op: String {
        switch self {
        case .ping: return "ping"
        case .key: return "key"
        case .hotkey: return "hotkey"
        case .type: return "type"
        case .mouseMove: return "mouse_move"
        case .mouseClick: return "mouse_click"
        case .mouseDown: return "mouse_down"
        case .mouseUp: return "mouse_up"
        case .mouseScroll: return "mouse_scroll"
        case .releaseAll: return "release_all"
        }
    }

    /// 是否会产生 HID 输入（用于超时后的"结果不明确"提示）。
    public var hasSideEffects: Bool { if case .ping = self { return false } else { return true } }

    /// 固件侧预计耗时（毫秒），与 `cu2_actions.c` 的时序一致。
    public var estimatedMilliseconds: Int {
        func chunks(_ dx: Int, _ dy: Int, step: Int = 4) -> Int { let m = max(abs(dx), abs(dy)); return m == 0 ? 0 : (m + step - 1) / step }
        switch self {
        case .ping: return 0
        case .key, .hotkey: return 40
        case .type(let keys): return keys.count * 24
        case .mouseMove(let dx, let dy): return chunks(dx, dy) * 8
        case .mouseClick(_, let count): return count * 70
        case .mouseDown: return 30
        case .mouseUp: return 40
        case .mouseScroll(let dx, let dy): return chunks(dx, dy, step: 127) * 8
        case .releaseAll: return 60
        }
    }

    func validate() throws {
        switch self {
        case .ping, .key, .releaseAll, .mouseDown, .mouseUp:
            break
        case .hotkey(_, let mods):
            if mods.isEmpty { throw CommandError.emptyModifiers }
        case .type(let keys):
            if keys.isEmpty { throw CommandError.emptyKeys }
            if keys.count > CU2Protocol.typeMax { throw CommandError.tooManyKeys(keys.count) }
            if keys.contains(where: { $0.keycode < 1 || $0.keycode > 231 }) { throw CommandError.keyOutOfRange }
        case .mouseMove(let dx, let dy):
            if abs(dx) > CU2Protocol.moveMax { throw CommandError.outOfRange(field: "dx", value: dx, limit: CU2Protocol.moveMax) }
            if abs(dy) > CU2Protocol.moveMax { throw CommandError.outOfRange(field: "dy", value: dy, limit: CU2Protocol.moveMax) }
        case .mouseClick(_, let count):
            if count < 1 || count > CU2Protocol.clickMax { throw CommandError.badCount(count) }
        case .mouseScroll(let dx, let dy):
            if abs(dx) > CU2Protocol.scrollMax { throw CommandError.outOfRange(field: "dx", value: dx, limit: CU2Protocol.scrollMax) }
            if abs(dy) > CU2Protocol.scrollMax { throw CommandError.outOfRange(field: "dy", value: dy, limit: CU2Protocol.scrollMax) }
            if dx == 0 && dy == 0 { throw CommandError.zeroScroll }
        }
    }
}

/// 一条带 ID 的指令。构造时校验参数，`encodedLine()` 输出含换行的 JSON 行。
public struct Command: Equatable, Sendable {
    public let id: String
    public let body: CommandBody

    public init(id: String, body: CommandBody) throws {
        guard Command.isValidID(id) else { throw CommandError.invalidID(id) }
        try body.validate()
        self.id = id
        self.body = body
    }

    public static func isValidID(_ id: String) -> Bool {
        guard !id.isEmpty, id.utf8.count <= CU2Protocol.idMax else { return false }
        return id.utf8.allSatisfy { $0 >= 0x21 && $0 <= 0x7E && $0 != UInt8(ascii: "\"") && $0 != UInt8(ascii: "\\") }
    }

    /// 键顺序固定：v, id, op, 然后是按字母序的参数，便于日志比对。
    public func encodedLine() -> String {
        var parts = ["\"v\":\(CU2Protocol.version)", "\"id\":\"\(id)\"", "\"op\":\"\(body.op)\""]
        func mods(_ m: [Modifier]) -> String { "[" + m.map { "\"\($0.rawValue)\"" }.joined(separator: ",") + "]" }
        switch body {
        case .ping, .releaseAll:
            break
        case .key(let key, let modifiers):
            parts.append("\"key\":\"\(key.rawValue)\"")
            if !modifiers.isEmpty { parts.append("\"modifiers\":\(mods(modifiers))") }
        case .hotkey(let key, let modifiers):
            parts.append("\"key\":\"\(key.rawValue)\"")
            parts.append("\"modifiers\":\(mods(modifiers))")
        case .type(let keys):
            parts.append("\"keys\":[" + keys.map { "[\($0.modifier),\($0.keycode)]" }.joined(separator: ",") + "]")
        case .mouseMove(let dx, let dy):
            parts.append("\"dx\":\(dx)")
            parts.append("\"dy\":\(dy)")
        case .mouseClick(let button, let count):
            parts.append("\"button\":\"\(button.rawValue)\"")
            if count != 1 { parts.append("\"count\":\(count)") }
        case .mouseDown(let button), .mouseUp(let button):
            parts.append("\"button\":\"\(button.rawValue)\"")
        case .mouseScroll(let dx, let dy):
            parts.append("\"dx\":\(dx)")
            parts.append("\"dy\":\(dy)")
        }
        return "{" + parts.joined(separator: ",") + "}\n"
    }
}
