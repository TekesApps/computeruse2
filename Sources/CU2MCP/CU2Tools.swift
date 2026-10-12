import AppKit
import CU2Protocol
import CU2Transport
import Foundation

/// CU2 工具集：懒连接板子，串口出错时丢弃连接下次重开。
public final class CU2Tools {
    public static let version = "0.1.0"

    private var session: CU2Session?
    private let preferredSerial: String?
    private let log: (String) -> Void

    public init(preferredSerial: String? = nil, log: @escaping (String) -> Void = { _ in }) {
        self.preferredSerial = preferredSerial
        self.log = log
    }

    // MARK: - 连接

    private func connected() throws -> CU2Session {
        if let s = session { return s }
        let s = try CU2Session.open(serial: preferredSerial, log: { [log] in log($0) })
        session = s
        return s
    }

    /// 执行动作；串口层错误时关闭连接，让下次调用重新发现设备。
    private func withSession<T>(_ body: (CU2Session) throws -> T) throws -> T {
        let s = try connected()
        do { return try body(s) } catch let e as SerialError {
            session?.close(); session = nil
            throw e
        } catch let e as CU2Error {
            if case .completionTimeout = e { session?.close(); session = nil }
            if case .acceptTimeout = e { session?.close(); session = nil }
            throw e
        }
    }

    private static let completedNote = "（completed 只表示 USB 报告已发出，不代表目标 App 已收到或执行；请截图确认。）"

    // MARK: - 工具定义

    public var tools: [Tool] {
        [
            Tool(name: "cu2_status",
                 description: "查看 CU2 板子连接状态：串口路径、USB 序列号、固件与协议版本。板子未插或未刷固件时返回错误说明，不会崩溃。",
                 inputSchema: Tool.schema([:])) { [self] _ in
                let devices = DeviceDiscovery.allSerialDevices()
                let cu2 = devices.filter(\.looksLikeCU2)
                var lines: [String] = []
                if cu2.isEmpty {
                    lines.append("未找到 CU2 板子。")
                    lines.append("串口列表：" + (devices.isEmpty ? "（空）" : devices.map(\.path).joined(separator: ", ")))
                    lines.append("检查：数据线是否支持数据传输；裸板需先 cu2_flash。")
                    return .error(lines.joined(separator: "\n"))
                }
                do {
                    let s = try withSession { s in try s.ping() }
                    lines.append("已连接：\(session!.connection.device.path)")
                    for (k, v) in s.sorted(by: { $0.key < $1.key }) { lines.append("  \(k): \(v)") }
                    lines.append("  ready 事件：\(session!.readyEvent == nil ? "未收到" : "已收到")")
                    if CU2Tools.keyboardAssistantRunning() { lines.append("注意：macOS「键盘设置助理」正在运行，可调用 cu2_keyboard_assistant 自动完成。") }
                    return ToolResult(text: lines.joined(separator: "\n"))
                } catch {
                    lines.append("发现 \(cu2.count) 块 CU2 板子，但连接失败：\(error.localizedDescription)")
                    for d in cu2 { lines.append("  \(d)") }
                    return .error(lines.joined(separator: "\n"))
                }
            },

            Tool(name: "cu2_flash",
                 description: "把内嵌固件刷入处于 BOOT 模式的 RP2040-Zero。前提：用户按住 BOOT 键插入板子，Finder 出现 RPI-RP2 卷。刷完后板子自动重启并重新枚举，本工具会等待并 ping 确认。",
                 inputSchema: Tool.schema([:])) { [self] _ in
                try flash()
            },

            Tool(name: "cu2_type",
                 description: "通过 USB 键盘输入英文/数字/标点文本（US 布局），\\n 变为 Enter。不支持中文，中文请用 cu2_paste_text。输入前先截图确认焦点在目标输入框。" + CU2Tools.completedNote,
                 inputSchema: Tool.schema([
                    "text": ["type": "string", "description": "要输入的 ASCII 文本"],
                    "chars_per_second": ["type": "number", "description": "模拟打字速度，例如 8；0 或省略为固件默认（约 40 字/秒）"],
                 ], required: ["text"])) { [self] args in
                guard let text = args["text"] as? String, !text.isEmpty else { return .error("text 不能为空") }
                let cps = (args["chars_per_second"] as? Double) ?? Double(args["chars_per_second"] as? Int ?? 0)
                if cps > 0 {
                    let previous = InputSource.ensureASCIILayout()
                    defer { InputSource.restore(previous) }
                    for ch in text {
                        try withSession { try $0.typeText(String(ch), ensureASCIIInputSource: false) }
                        Thread.sleep(forTimeInterval: 1.0 / cps)
                    }
                } else {
                    try withSession { try $0.typeText(text) }
                }
                return ToolResult(text: "已输入 \(text.count) 个字符。" + CU2Tools.completedNote)
            },

            Tool(name: "cu2_paste_text",
                 description: "输入任意 Unicode 文本（含中文）：先写入 macOS 剪贴板，再通过 USB 键盘按 Command+V。会覆盖用户当前剪贴板内容。输入前先截图确认焦点在目标输入框。chars_per_second>0 时按该速度分段粘贴，看起来像人在逐字打字（默认 0 = 一次贴完）。" + CU2Tools.completedNote,
                 inputSchema: Tool.schema([
                    "text": ["type": "string", "description": "要粘贴的文本"],
                    "chars_per_second": ["type": "number", "description": "模拟打字速度，例如 6；0 或省略为一次贴完"],
                 ], required: ["text"])) { [self] args in
                guard let text = args["text"] as? String, !text.isEmpty else { return .error("text 不能为空") }
                let cps = (args["chars_per_second"] as? Double) ?? Double(args["chars_per_second"] as? Int ?? 0)
                let chunks: [String] = cps > 0 ? CU2Tools.chunk(text, charsPerChunk: 1) : [text]   // 逐字
                for (i, piece) in chunks.enumerated() {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    guard pb.setString(piece, forType: .string) else { return .error("写入剪贴板失败") }
                    Thread.sleep(forTimeInterval: 0.05)
                    try withSession { try $0.hotkey([.gui], KeyName("V")!) }
                    if cps > 0, i < chunks.count - 1 {
                        Thread.sleep(forTimeInterval: Double(piece.count) / cps)
                    }
                }
                return ToolResult(text: "已通过剪贴板粘贴 \(text.count) 个字符（\(chunks.count) 段）。" + CU2Tools.completedNote)
            },

            Tool(name: "cu2_key",
                 description: "按一次键（按下并释放），可带修饰键。键名如 ENTER、TAB、ESC、BACKSPACE、UP/DOWN/LEFT/RIGHT、F1-F12、A-Z、0-9。注意：发送消息的快捷键因 App 而异，不要默认 Enter 就是发送。" + CU2Tools.completedNote,
                 inputSchema: Tool.schema([
                    "key": ["type": "string", "description": "键名"],
                    "modifiers": ["type": "array", "items": ["type": "string", "enum": ["CTRL", "SHIFT", "ALT", "GUI"]], "description": "修饰键，GUI=Command，ALT=Option"],
                 ], required: ["key"])) { [self] args in
                guard let name = args["key"] as? String, let key = KeyName(name) else { return .error("未知键名：\(args["key"] ?? "")") }
                let mods = try parseModifiers(args["modifiers"])
                try withSession { try $0.pressKey(key, modifiers: mods) }
                return ToolResult(text: "已按 \((mods.map(\.rawValue) + [key.rawValue]).joined(separator: "+"))。" + CU2Tools.completedNote)
            },

            Tool(name: "cu2_hotkey",
                 description: "按快捷键组合，例如 GUI+V、GUI+SHIFT+Z、CTRL+C。GUI=Command，ALT=Option。" + CU2Tools.completedNote,
                 inputSchema: Tool.schema(["combo": ["type": "string", "description": "用 + 连接，最后一个是键名，例如 GUI+V"]], required: ["combo"])) { [self] args in
                guard let combo = args["combo"] as? String else { return .error("缺少 combo") }
                let parts = combo.split(separator: "+").map(String.init)
                guard parts.count >= 2, let key = KeyName(parts.last!) else { return .error("combo 需要至少一个修饰键和一个键名，例如 GUI+V") }
                let mods = try parseModifiers(Array(parts.dropLast()))
                try withSession { try $0.hotkey(mods, key) }
                return ToolResult(text: "已发送 \(combo.uppercased())。" + CU2Tools.completedNote)
            },

            Tool(name: "cu2_mouse_position",
                 description: "读取当前鼠标光标在屏幕上的坐标（原点左上，单位为点，与截图坐标一致）。不需要额外权限。",
                 inputSchema: Tool.schema([:])) { _ in
                let p = CU2Tools.cursorPosition()
                return ToolResult(text: "x=\(Int(p.x.rounded())) y=\(Int(p.y.rounded()))")
            },

            Tool(name: "cu2_mouse_move",
                 description: "鼠标相对移动。dx 右为正，dy 下为正。单位是 HID 位移量，经 macOS 加速后不等于像素；需要到达具体坐标请用 cu2_mouse_move_to。",
                 inputSchema: Tool.schema([
                    "dx": ["type": "integer", "description": "-4096…4096"],
                    "dy": ["type": "integer", "description": "-4096…4096"],
                 ], required: ["dx", "dy"])) { [self] args in
                let dx = intArg(args, "dx"), dy = intArg(args, "dy")
                let before = CU2Tools.cursorPosition()
                try withSession { try $0.moveMouse(dx: dx, dy: dy) }
                Thread.sleep(forTimeInterval: 0.05)
                let after = CU2Tools.cursorPosition()
                return ToolResult(text: "已发送 dx=\(dx) dy=\(dy)；光标 (\(Int(before.x)),\(Int(before.y))) → (\(Int(after.x)),\(Int(after.y)))")
            },

            Tool(name: "cu2_mouse_move_to",
                 description: "把光标移到屏幕坐标 (x,y)：默认沿一条带缓动和轻微抖动的曲线移动（更可靠地触发沿途 hover、避免匀速直线），并读光标做闭环修正落点。坐标原点左上，与截图一致。straight=true 走直线。到达后不点击。",
                 inputSchema: Tool.schema([
                    "x": ["type": "integer"], "y": ["type": "integer"],
                    "tolerance": ["type": "integer", "description": "允许误差（点），默认 2"],
                    "straight": ["type": "boolean", "description": "true = 走直线，不走曲线；默认 false"],
                    "jitter": ["type": "number", "description": "中间点像素抖动幅度，默认 1.5，0 为不抖"],
                 ], required: ["x", "y"])) { [self] args in
                let straight = (args["straight"] as? Bool) ?? false
                let jitter = (args["jitter"] as? Double) ?? Double(args["jitter"] as? Int ?? -1)
                return try moveTo(x: intArg(args, "x"), y: intArg(args, "y"),
                                  tolerance: max(1, args["tolerance"] as? Int ?? 2),
                                  curved: !straight, jitter: jitter < 0 ? 1.5 : jitter)
            },

            Tool(name: "cu2_click",
                 description: "在当前光标位置点击鼠标（按下并释放）。先用 cu2_mouse_move_to 定位并截图确认，再点击。" + CU2Tools.completedNote,
                 inputSchema: Tool.schema([
                    "button": ["type": "string", "enum": ["left", "right", "middle"], "description": "默认 left"],
                    "count": ["type": "integer", "description": "1–3，默认 1；2 为双击"],
                 ])) { [self] args in
                let button = MouseButton(name: args["button"] as? String ?? "left") ?? .left
                let count = args["count"] as? Int ?? 1
                try withSession { try $0.click(button, count: count) }
                let p = CU2Tools.cursorPosition()
                return ToolResult(text: "已在 (\(Int(p.x)),\(Int(p.y))) 点击 \(button.rawValue) ×\(count)。" + CU2Tools.completedNote)
            },

            Tool(name: "cu2_scroll",
                 description: "在当前光标位置滚动滚轮。dy 正=向上（内容向下），负=向下；dx 为横向。",
                 inputSchema: Tool.schema([
                    "dy": ["type": "integer", "description": "-1024…1024"],
                    "dx": ["type": "integer", "description": "-1024…1024，默认 0"],
                 ], required: ["dy"])) { [self] args in
                let dy = intArg(args, "dy"), dx = intArg(args, "dx")
                try withSession { try $0.scroll(dx: dx, dy: dy) }
                return ToolResult(text: "已滚动 dy=\(dy) dx=\(dx)。")
            },

            Tool(name: "cu2_release_all",
                 description: "释放所有按键与鼠标按钮，并清空板子上尚未执行的指令。修饰键卡住、拖拽异常或任何不确定状态时先调用它。",
                 inputSchema: Tool.schema([:])) { [self] _ in
                try withSession { try $0.releaseAll() }
                return ToolResult(text: "已释放全部按键与鼠标按钮。")
            },

            Tool(name: "cu2_keyboard_assistant",
                 description: "macOS 第一次见到这块板子时可能弹出「键盘设置助理」，要求按左 Shift 右边和右 Shift 左边的键。本工具检测该助理是否在运行，在运行时才通过板子依次发送 Z 和 /，然后按 Enter 确认 ANSI 布局；不在运行时不发送任何按键。",
                 inputSchema: Tool.schema([:])) { [self] _ in
                guard CU2Tools.keyboardAssistantRunning() else { return ToolResult(text: "键盘设置助理没有在运行，未发送任何按键。") }
                try withSession { s in
                    try s.pressKey(KeyName("Z")!)
                    Thread.sleep(forTimeInterval: 1.0)
                    try s.pressKey(KeyName("SLASH")!)
                    Thread.sleep(forTimeInterval: 1.5)
                }
                if CU2Tools.keyboardAssistantRunning() {
                    try withSession { try $0.pressKey(.enter) }
                    Thread.sleep(forTimeInterval: 1.0)
                }
                return ToolResult(text: CU2Tools.keyboardAssistantRunning() ? "已发送 Z、/、Enter，但助理仍在运行；请截图查看它现在要求什么。" : "已完成键盘识别，助理已关闭。")
            },

            Tool(name: "cu2_screenshot",
                 description: "截取主屏幕并返回 PNG（默认缩放到宽 1440 以节省 token）。需要为运行本 MCP 的客户端授予「屏幕录制」权限；未授权时截图只有桌面壁纸没有窗口。用于每次输入前确认焦点、输入后确认结果。",
                 inputSchema: Tool.schema(["max_width": ["type": "integer", "description": "缩放后的最大宽度（点），默认 1440，0 为不缩放"]])) { args in
                let maxWidth = args["max_width"] as? Int ?? 1440
                return try CU2Tools.screenshot(maxWidth: maxWidth)
            },
        ]
    }

    // MARK: - 实现细节

    /// 按字符数切段；标点后单独成段，让停顿落在自然位置。
    static func chunk(_ text: String, charsPerChunk n: Int) -> [String] {
        var out: [String] = []
        var cur = ""
        for ch in text {
            cur.append(ch)
            if cur.count >= n || "，。！？、；：,.!?;: \n".contains(ch) { out.append(cur); cur = "" }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    private func intArg(_ args: [String: Any], _ key: String) -> Int {
        if let i = args[key] as? Int { return i }
        if let d = args[key] as? Double { return Int(d) }
        if let s = args[key] as? String, let i = Int(s) { return i }
        return 0
    }

    private func parseModifiers(_ any: Any?) throws -> [Modifier] {
        guard let names = any as? [String] else { return [] }
        return try names.map { n in
            guard let m = Modifier(name: n) else { throw ToolError("未知修饰键：\(n)") }
            return m
        }
    }

    /// 各屏幕范围，换算为 CGEvent 使用的左上原点坐标系（主屏高度为翻转基准）。
    static func screenBounds() -> [CGRect]? {
        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height else { return nil }
        return screens.map { s in
            CGRect(x: s.frame.minX, y: primaryHeight - s.frame.maxY, width: s.frame.width, height: s.frame.height)
        }
    }

    static func isOnScreen(_ p: CGPoint, _ bounds: [CGRect]) -> Bool {
        // maxX/maxY 处光标实际最多到 max-1，用半开区间
        bounds.contains { p.x >= $0.minX && p.x < $0.maxX && p.y >= $0.minY && p.y < $0.maxY }
    }

    static func keyboardAssistantRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.apple.KeyboardSetupAssistant" }
    }

    static func cursorPosition() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    /// 闭环定位：默认沿一条贝塞尔曲线经过若干路点（两端更慢），每段读光标、按估计的"点/位移单位"比例
    /// 发送相对位移修正。macOS 指针加速使比例随速度变化，逐轮估计。curved=false 时直奔目标。
    /// 曲线用于提高 hover 触发可靠性与移动真实度，不针对任何机器人检测。
    private func moveTo(x: Int, y: Int, tolerance: Int, curved: Bool, jitter: Double) throws -> ToolResult {
        let target = CGPoint(x: Double(x), y: Double(y))
        // 目标必须落在某块屏幕内，否则系统会把光标钳在边缘，闭环永远到不了
        if let bounds = CU2Tools.screenBounds(), !CU2Tools.isOnScreen(target, bounds) {
            let desc = bounds.map { "(\(Int($0.minX)),\(Int($0.minY)))–(\(Int($0.maxX)),\(Int($0.maxY)))" }.joined(separator: "，")
            return .error("目标 (\(x),\(y)) 不在任何屏幕内。当前屏幕范围（左上原点）：\(desc)。请用最新截图换算坐标。")
        }
        let start = CU2Tools.cursorPosition()
        let dist = hypot(target.x - start.x, target.y - start.y)

        var rng = SystemRandomNumberGenerator()
        let path: [CGPoint]
        if curved && dist >= 25 {
            let steps = max(4, min(24, Int(dist / 40)))
            path = MousePath.waypoints(from: start, to: target, steps: steps, jitter: jitter, using: &rng)
        } else {
            path = [target]   // 太近或指定直线：单段直奔
        }

        var ratio = 1.0   // 每单位位移对应的点数
        for (idx, wp) in path.enumerated() {
            let isLast = idx == path.count - 1
            let tol = isLast ? Double(tolerance) : max(8.0, Double(tolerance))
            let maxIter = isLast ? 8 : 3
            for _ in 0..<maxIter {
                let p = CU2Tools.cursorPosition()
                let ex = wp.x - p.x, ey = wp.y - p.y
                if abs(ex) <= tol && abs(ey) <= tol { break }
                // 按比例统一缩放到每轮最大 400 单位；两轴分别钳位会扭曲方向（实测直线模式因此斜走 45°、偏离 185 点）
                var fx = ex / ratio, fy = ey / ratio
                let m = max(abs(fx), abs(fy))
                if m > 400 { fx *= 400 / m; fy *= 400 / m }
                let ux = Int(fx.rounded()), uy = Int(fy.rounded())
                if ux == 0 && uy == 0 { break }
                try withSession { s in
                    if s.firmwareChunksMouseMoves { try s.moveMouse(dx: ux, dy: uy) } else { try s.moveMouseSmooth(dx: ux, dy: uy) }
                }
                // 收尾放慢，配合两端更密的路点形成变速
                Thread.sleep(forTimeInterval: isLast ? 0.05 : 0.03)
                let q = CU2Tools.cursorPosition()
                let movedPx = hypot(q.x - p.x, q.y - p.y)
                let sentUnits = hypot(Double(ux), Double(uy))
                if sentUnits > 0, movedPx > 0.5 { ratio = max(0.2, min(8, movedPx / sentUnits)) }
            }
        }

        let p = CU2Tools.cursorPosition()
        if abs(p.x - target.x) <= Double(tolerance) && abs(p.y - target.y) <= Double(tolerance) {
            let kind = (curved && dist >= 25) ? "曲线 \(path.count) 段" : "直线"
            return ToolResult(text: "已到达 (\(Int(p.x)),\(Int(p.y)))，目标 (\(x),\(y))，\(kind)。")
        }
        return .error("未能到达 (\(x),\(y))，当前 (\(Int(p.x)),\(Int(p.y)))。可传 straight:true 或调大 tolerance 重试。")
    }

    // MARK: - 固件刷写

    public static let bootVolume = "/Volumes/RPI-RP2"

    /// 查找内嵌 UF2：环境变量 CU2_UF2 → 资源包 → 仓库 outputs/。
    public static func embeddedUF2URL() -> URL? {
        if let env = ProcessInfo.processInfo.environment["CU2_UF2"], FileManager.default.fileExists(atPath: env) {
            return URL(fileURLWithPath: env)
        }
        if let url = Bundle.module.url(forResource: "cu2_rp2040", withExtension: "uf2") { return url }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        // .build/<config>/cu2-mcp → 仓库根
        let repo = exe.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let candidate = repo.appendingPathComponent("outputs/cu2_rp2040.uf2")
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }

    private func flash() throws -> ToolResult {
        let fm = FileManager.default
        guard fm.fileExists(atPath: CU2Tools.bootVolume) else {
            return .error("未找到 \(CU2Tools.bootVolume)。请让用户按住板子上的 BOOT 键插入 USB，等 Finder 出现 RPI-RP2 卷后再调用。")
        }
        guard let uf2 = CU2Tools.embeddedUF2URL() else {
            return .error("找不到内嵌固件 cu2_rp2040.uf2。请先运行 scripts/build-firmware.sh，或设置 CU2_UF2 环境变量。")
        }
        session?.close(); session = nil

        let dest = URL(fileURLWithPath: CU2Tools.bootVolume).appendingPathComponent("cu2_rp2040.uf2")
        let data = try Data(contentsOf: uf2)
        do {
            try data.write(to: dest)
        } catch {
            // 板子在收完最后一块后立即重启，卷消失，写入收尾可能报错；只要卷随后消失就视为成功
            if fm.fileExists(atPath: CU2Tools.bootVolume) { throw ToolError("写入 UF2 失败：\(error.localizedDescription)") }
        }

        // 等卷消失（板子重启）
        var waited = 0.0
        while fm.fileExists(atPath: CU2Tools.bootVolume), waited < 10 { Thread.sleep(forTimeInterval: 0.25); waited += 0.25 }
        if fm.fileExists(atPath: CU2Tools.bootVolume) {
            return .error("UF2 已复制但 RPI-RP2 卷未消失，板子可能没有重启。请拔插后重试。")
        }
        // 等 CDC 重新枚举
        waited = 0
        while DeviceDiscovery.cu2Devices().isEmpty, waited < 15 { Thread.sleep(forTimeInterval: 0.5); waited += 0.5 }
        guard !DeviceDiscovery.cu2Devices().isEmpty else {
            return .error("固件已写入，但 15 秒内没有枚举出 CU2 串口。请拔插板子后调用 cu2_status。")
        }
        Thread.sleep(forTimeInterval: 0.5)
        let info = try withSession { try $0.ping() }
        let desc = info.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        return ToolResult(text: "刷写完成，板子已重新枚举并响应 ping：\(desc)（UF2 \(data.count) 字节）")
    }

    // MARK: - 截图

    static func screenshot(maxWidth: Int) throws -> ToolResult {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("cu2-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-t", "png", tmp.path]   // -x 静音
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0, let image = NSImage(contentsOf: tmp) else {
            throw ToolError("screencapture 失败（退出码 \(p.terminationStatus)）")
        }
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw ToolError("无法解码截图") }
        let screenPoints = NSScreen.main?.frame.size ?? CGSize(width: cg.width, height: cg.height)
        var out = cg
        if maxWidth > 0, cg.width > maxWidth {
            let scale = Double(maxWidth) / Double(cg.width)
            let w = maxWidth, h = Int(Double(cg.height) * scale)
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let scaled = { ctx.interpolationQuality = .high; ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h)); return ctx.makeImage() }() else {
                throw ToolError("缩放截图失败")
            }
            out = scaled
        }
        let rep = NSBitmapImageRep(cgImage: out)
        guard let png = rep.representation(using: .png, properties: [:]) else { throw ToolError("PNG 编码失败") }
        let factor = Double(screenPoints.width) / Double(out.width)
        let text = "截图 \(out.width)×\(out.height) 像素；屏幕 \(Int(screenPoints.width))×\(Int(screenPoints.height)) 点。图中坐标 × \(String(format: "%.3f", factor)) = 屏幕坐标（用于 cu2_mouse_move_to）。若只看到壁纸没有窗口，说明未授予屏幕录制权限。"
        return ToolResult(text: text, images: [(png, "image/png")])
    }
}

public struct ToolError: LocalizedError {
    public let message: String
    public init(_ m: String) { message = m }
    public var errorDescription: String? { message }
}
