import CU2Protocol
import Foundation

public enum CU2Error: LocalizedError {
    case noDevice
    case multipleDevices([SerialDevice])
    case notCU2(SerialDevice)
    case protocolMismatch(expected: Int, got: String?)
    case firmwareError(id: String, code: String, message: String?)
    /// accepted 超时：指令未被固件确认，可安全视为未执行。
    case acceptTimeout(id: String)
    /// completed 超时：指令已入队但未确认完成，结果不明确，不得盲目重试。
    case completionTimeout(id: String, hasSideEffects: Bool)
    case unexpectedResponse(String)

    public var errorDescription: String? {
        switch self {
        case .noDevice: return "未找到 CU2 板子。请确认已烧录固件、使用支持数据传输的 USB-C 线，并运行 `cu2ctl list` 查看串口。"
        case .multipleDevices(let d): return "发现多块 CU2 板子，请用 --device <serial> 指定：\n" + d.map { "  \($0)" }.joined(separator: "\n")
        case .notCU2(let d): return "串口不是 CU2 板子：\(d)"
        case .protocolMismatch(let e, let g): return "协议版本不匹配：期望 \(e)，固件回 \(g ?? "无")"
        case .firmwareError(let id, let code, let msg): return "固件拒绝指令 \(id)：\(code)\(msg.map { "（\($0)）" } ?? "")"
        case .acceptTimeout(let id): return "指令 \(id) 未在超时内被固件确认（未执行）"
        case .completionTimeout(let id, let side): return "指令 \(id) 已入队但未确认完成；" + (side ? "结果不明确，请截图确认，勿盲目重试。" : "")
        case .unexpectedResponse(let s): return "意外回执：\(s)"
        }
    }
}

/// 对一块 CU2 板子的串口连接：同步请求/回执，超时不重试。
public final class CU2Connection {
    public let device: SerialDevice
    public var log: ((String) -> Void)?
    public private(set) var events: [Event] = []

    private let port: SerialPort
    private var framer = LineFramer()
    private var pending: [Message] = []

    public static let acceptTimeout: TimeInterval = 1.0

    public init(device: SerialDevice) throws {
        self.device = device
        self.port = try SerialPort(path: device.path)
    }

    public convenience init(path: String) throws {
        let dev = DeviceDiscovery.allSerialDevices().first { $0.path == path }
            ?? SerialDevice(path: path, vendorID: nil, productID: nil, manufacturer: nil, product: nil, serialNumber: nil)
        try self.init(device: dev)
    }

    public func close() { port.closePort() }

    /// 读取并缓存到期前收到的所有消息（用于等待 ready 事件或调试）。
    @discardableResult
    public func drain(for duration: TimeInterval) throws -> [Message] {
        let deadline = Date().addingTimeInterval(duration)
        var got: [Message] = []
        while Date() < deadline {
            let remaining = deadline.timeIntervalSinceNow
            guard let msg = try readMessage(timeout: max(0, remaining)) else { break }
            got.append(msg)
        }
        pending.append(contentsOf: got)
        return got
    }

    /// 发送指令并等待终态回执。
    public func send(_ command: Command) throws -> Response {
        let line = command.encodedLine()
        log?("→ \(line.dropLast())")
        try port.write(Data(line.utf8))

        let acceptDeadline = Date().addingTimeInterval(CU2Connection.acceptTimeout)
        let completeTimeout = CU2Connection.acceptTimeout + Double(command.body.estimatedMilliseconds) * 2 / 1000
        let completeDeadline = Date().addingTimeInterval(completeTimeout)

        var accepted = false
        while true {
            let deadline = accepted ? completeDeadline : acceptDeadline
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                if accepted { throw CU2Error.completionTimeout(id: command.id, hasSideEffects: command.body.hasSideEffects) }
                throw CU2Error.acceptTimeout(id: command.id)
            }
            guard let msg = try nextMessage(timeout: remaining) else { continue }
            switch msg {
            case .event(let e):
                events.append(e)
                if e.name == "ready", accepted {
                    // 固件在指令执行中重置了连接状态
                    throw CU2Error.completionTimeout(id: command.id, hasSideEffects: command.body.hasSideEffects)
                }
            case .response(let r):
                guard r.id == command.id else {
                    log?("(忽略非本指令回执 id=\(r.id ?? "null"))")
                    continue
                }
                switch r.status {
                case .accepted:
                    accepted = true
                case .completed:
                    return r
                case .error:
                    throw CU2Error.firmwareError(id: command.id, code: r.code ?? "unknown", message: r.message)
                }
            }
        }
    }

    /// 调试用：原样写入一行（自动补换行），返回 duration 内收到的全部消息。不做协议校验、不去重。
    public func sendRaw(_ line: String, collectFor duration: TimeInterval = 2.0) throws -> [Message] {
        let text = line.hasSuffix("\n") ? line : line + "\n"
        log?("→ \(text.dropLast())")
        try port.write(Data(text.utf8))
        var got: [Message] = []
        let deadline = Date().addingTimeInterval(duration)
        while Date() < deadline, let msg = try readMessage(timeout: max(0, deadline.timeIntervalSinceNow)) {
            got.append(msg)
        }
        return got
    }

    private func nextMessage(timeout: TimeInterval) throws -> Message? {
        if !pending.isEmpty { return pending.removeFirst() }
        return try readMessage(timeout: timeout)
    }

    private var lineQueue: [String] = []

    private func readMessage(timeout: TimeInterval) throws -> Message? {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if !lineQueue.isEmpty {
                let line = lineQueue.removeFirst()
                log?("← \(line)")
                do { return try Message.parse(line: line) } catch {
                    log?("(无法解析：\(error.localizedDescription))")
                    continue
                }
            }
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { return nil }
            let data = try port.read(timeout: remaining)
            if data.isEmpty { continue }
            lineQueue.append(contentsOf: framer.push(data))
        }
    }
}
