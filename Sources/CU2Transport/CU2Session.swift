import CU2Protocol
import Foundation

/// 高层会话：选设备 → 打开 → ping 校验 → 提供显式键鼠动作。
public final class CU2Session {
    public let connection: CU2Connection
    public private(set) var firmwareInfo: [String: String] = [:]
    /// 打开串口时固件发出的 ready 事件（含 proto/fw）；nil 表示没收到（旧固件或时序问题）。
    public internal(set) var readyEvent: Event?

    /// 固件是否 ≥ 0.2.0（mouse_move 自带 ≤4 单位拆分）。
    public var firmwareChunksMouseMoves: Bool {
        guard let fw = firmwareInfo["fw"] else { return false }
        let parts = fw.split(separator: ".").compactMap { Int($0) }
        return parts.count >= 2 && (parts[0] > 0 || parts[1] >= 2)
    }
    private var ids = CommandIDGenerator()

    public var log: ((String) -> Void)? {
        get { connection.log }
        set { connection.log = newValue }
    }

    /// 按稳定身份选择设备。`serial` 指定时精确匹配；否则要求恰好一块 CU2 板子。`path` 指定时跳过身份过滤但仍需 ping 通过。
    public static func open(serial: String? = nil, path: String? = nil, log: ((String) -> Void)? = nil) throws -> CU2Session {
        let device: SerialDevice
        if let path {
            device = DeviceDiscovery.allSerialDevices().first { $0.path == path }
                ?? SerialDevice(path: path, vendorID: nil, productID: nil, manufacturer: nil, product: nil, serialNumber: nil)
        } else {
            let candidates = DeviceDiscovery.cu2Devices()
            if let serial {
                guard let d = candidates.first(where: { $0.serialNumber?.caseInsensitiveCompare(serial) == .orderedSame }) else {
                    throw CU2Error.noDevice
                }
                device = d
            } else {
                guard !candidates.isEmpty else { throw CU2Error.noDevice }
                guard candidates.count == 1 else { throw CU2Error.multipleDevices(candidates) }
                device = candidates[0]
            }
        }
        let conn = try CU2Connection(device: device)
        conn.log = log
        let session = CU2Session(connection: conn)
        // DTR 置位后固件会发 ready 事件；给它一点时间，同时清掉可能残留的旧数据
        let initial = try conn.drain(for: 0.3)
        session.readyEvent = initial.compactMap { if case .event(let e) = $0, e.name == "ready" { return e } else { return nil } }.first
        try session.ping()
        return session
    }

    public init(connection: CU2Connection) {
        self.connection = connection
    }

    public func close() { connection.close() }

    @discardableResult
    public func run(_ body: CommandBody) throws -> Response {
        let cmd = try Command(id: ids.next(), body: body)
        return try connection.send(cmd)
    }

    /// ping 并校验协议版本；记录固件信息。
    @discardableResult
    public func ping() throws -> [String: String] {
        let r = try run(.ping)
        guard r.info["proto"] == String(CU2Protocol.version) else {
            throw CU2Error.protocolMismatch(expected: CU2Protocol.version, got: r.info["proto"])
        }
        firmwareInfo = r.info
        return r.info
    }

    /// 输入英文文本；`\n` 拆成 ENTER，其他字符经 US 布局映射。每 64 个按键一条指令。
    /// `ensureASCIIInputSource` 为 true 时先把系统输入源切到 ABC 布局（中文输入法会把按键变成拼音候选），打完恢复。
    public func typeText(_ text: String, ensureASCIIInputSource: Bool = true) throws {
        let previous = ensureASCIIInputSource ? InputSource.ensureASCIILayout() : nil
        defer { InputSource.restore(previous) }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (i, segment) in lines.enumerated() {
            if !segment.isEmpty {
                let presses = try KeyPress.presses(for: String(segment))
                for chunk in stride(from: 0, to: presses.count, by: CU2Protocol.typeMax) {
                    try run(.type(Array(presses[chunk..<min(chunk + CU2Protocol.typeMax, presses.count)])))
                }
            }
            if i < lines.count - 1 { try run(.key(.enter, modifiers: [])) }
        }
    }

    public func pressKey(_ key: KeyName, modifiers: [Modifier] = []) throws {
        try run(.key(key, modifiers: modifiers))
    }

    public func hotkey(_ modifiers: [Modifier], _ key: KeyName) throws {
        try run(.hotkey(key, modifiers: modifiers))
    }

    /// 相对移动；超出单条上限时自动拆成多条指令。
    public func moveMouse(dx: Int, dy: Int) throws {
        var rx = dx, ry = dy
        let limit = CU2Protocol.moveMax
        while rx != 0 || ry != 0 {
            let sx = max(-limit, min(limit, rx)), sy = max(-limit, min(limit, ry))
            try run(.mouseMove(dx: sx, dy: sy))
            rx -= sx; ry -= sy
        }
    }

    /// 慢速相对移动：每条指令 ≤ step 单位。macOS 指针加速在每报告 ≤4 单位时接近 1:1，
    /// 固件当前按 127/报告拆分会触发最大加速（实测 100 单位 → 1268 点）。固件改小步长前用此方法定位。
    public func moveMouseSmooth(dx: Int, dy: Int, step: Int = 4) throws {
        var rx = dx, ry = dy
        let s = max(1, min(127, step))
        while rx != 0 || ry != 0 {
            let sx = max(-s, min(s, rx)), sy = max(-s, min(s, ry))
            try run(.mouseMove(dx: sx, dy: sy))
            rx -= sx; ry -= sy
        }
    }

    public func click(_ button: MouseButton = .left, count: Int = 1) throws {
        try run(.mouseClick(button, count: count))
    }

    public func mouseDown(_ button: MouseButton) throws { try run(.mouseDown(button)) }
    public func mouseUp(_ button: MouseButton) throws { try run(.mouseUp(button)) }

    public func scroll(dx: Int = 0, dy: Int) throws {
        try run(.mouseScroll(dx: dx, dy: dy))
    }

    public func releaseAll() throws { try run(.releaseAll) }
}
