import Foundation

/// 修饰键名，与固件 `cu2_keys.c` 一致。`gui` 即 Mac Command，`alt` 即 Option。
public enum Modifier: String, CaseIterable, Sendable {
    case ctrl = "CTRL", shift = "SHIFT", alt = "ALT", gui = "GUI"
    case rctrl = "RCTRL", rshift = "RSHIFT", ralt = "RALT", rgui = "RGUI"

    public var mask: UInt8 {
        switch self {
        case .ctrl: return 0x01
        case .shift: return 0x02
        case .alt: return 0x04
        case .gui: return 0x08
        case .rctrl: return 0x10
        case .rshift: return 0x20
        case .ralt: return 0x40
        case .rgui: return 0x80
        }
    }

    /// 大小写不敏感解析，另接受 CMD/COMMAND/OPTION/CONTROL 等别名。
    public init?(name: String) {
        let upper = name.uppercased()
        let aliases: [String: Modifier] = [
            "CMD": .gui, "COMMAND": .gui, "META": .gui, "WIN": .gui,
            "OPTION": .alt, "OPT": .alt, "CONTROL": .ctrl,
        ]
        if let m = Modifier(rawValue: upper) { self = m } else if let m = aliases[upper] { self = m } else { return nil }
    }
}

/// 键名，与固件 `cu2_keys.c` 一致。
public struct KeyName: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String
    public let usage: UInt8

    public var description: String { rawValue }

    /// HID Keyboard/Keypad Page 用量 ID。
    public static let table: [String: UInt8] = {
        var t: [String: UInt8] = [
            "ENTER": 0x28, "ESC": 0x29, "BACKSPACE": 0x2A, "TAB": 0x2B, "SPACE": 0x2C,
            "MINUS": 0x2D, "EQUAL": 0x2E, "LBRACKET": 0x2F, "RBRACKET": 0x30, "BACKSLASH": 0x31,
            "SEMICOLON": 0x33, "QUOTE": 0x34, "GRAVE": 0x35, "COMMA": 0x36, "PERIOD": 0x37, "SLASH": 0x38,
            "CAPSLOCK": 0x39,
            "INSERT": 0x49, "HOME": 0x4A, "PAGEUP": 0x4B, "DELETE": 0x4C, "END": 0x4D, "PAGEDOWN": 0x4E,
            "RIGHT": 0x4F, "LEFT": 0x50, "DOWN": 0x51, "UP": 0x52,
        ]
        for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { t[String(c)] = UInt8(0x04 + i) }
        for i in 1...9 { t[String(i)] = UInt8(0x1E + i - 1) }
        t["0"] = 0x27
        for i in 1...12 { t["F\(i)"] = UInt8(0x3A + i - 1) }
        return t
    }()

    public init?(_ name: String) {
        let upper = name.uppercased()
        let aliases = ["RETURN": "ENTER", "ESCAPE": "ESC", "DEL": "DELETE", "PGUP": "PAGEUP", "PGDN": "PAGEDOWN"]
        let canonical = aliases[upper] ?? upper
        guard let usage = KeyName.table[canonical] else { return nil }
        self.rawValue = canonical
        self.usage = usage
    }

    public static let enter = KeyName("ENTER")!
    public static let tab = KeyName("TAB")!
    public static let esc = KeyName("ESC")!
}

public enum MouseButton: String, CaseIterable, Sendable {
    case left, right, middle

    public init?(name: String) {
        guard let b = MouseButton(rawValue: name.lowercased()) else { return nil }
        self = b
    }
}
