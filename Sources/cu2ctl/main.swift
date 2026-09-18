// cu2ctl：CU2 USB 键鼠桥的命令行测试入口。每个子命令只做一个显式动作。
import CU2Protocol
import CU2Transport
import Foundation

let usage = """
用法：cu2ctl [全局选项] <子命令> [参数]

全局选项：
  --device <serial>   按 USB 序列号选择板子（多块板时必填）
  --path <dev>        直接指定串口路径（跳过身份过滤，仍需 ping 通过）
  --delay <秒>        执行前等待，留时间把焦点切到文本编辑器等无害目标
  --verbose           打印收发的每一行

子命令：
  list                        列出所有串口并标出 CU2 板子
  ping                        连接并打印固件信息
  type <文本>                 输入英文/数字/标点文本，\\n 转为 Enter
  key <键名> [修饰键...]      按一次键，例如 key ENTER / key TAB GUI SHIFT
  hotkey <组合>               例如 hotkey GUI+V、hotkey CTRL+ALT+DELETE
  move <dx> <dy>              鼠标相对移动（右/下为正，单位不是屏幕像素）
  click [left|right|middle] [--count N]
  down <按钮> / up <按钮>     按住 / 松开鼠标按钮（拖拽）
  scroll <dy> [dx]            滚轮（dy 正=向上）
  release                     释放全部按键与鼠标按钮，清空队列
  raw <JSON 行>               发送原始指令行，并打印 2 秒内的全部回执（调试用）
  demo-mouse                  上下左右各移 100 再回到原位，验证鼠标链路

退出码：0 成功；1 参数错误；2 设备/协议错误；3 结果不明确（超时）
"""

struct Options {
    var device: String?
    var path: String?
    var delay: TimeInterval = 0
    var verbose = false
    var args: [String] = []
}

func parseOptions(_ argv: [String]) -> Options {
    var o = Options()
    var i = 0
    while i < argv.count {
        let a = argv[i]
        switch a {
        case "--device": i += 1; o.device = i < argv.count ? argv[i] : nil
        case "--path": i += 1; o.path = i < argv.count ? argv[i] : nil
        case "--delay": i += 1; o.delay = i < argv.count ? Double(argv[i]) ?? 0 : 0
        case "--verbose", "-v": o.verbose = true
        default: o.args.append(a)
        }
        i += 1
    }
    return o
}

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

func exitCode(for error: Error) -> Int32 {
    if let e = error as? CU2Error {
        switch e {
        case .completionTimeout: return 3
        default: return 2
        }
    }
    if error is CommandError { return 1 }
    return 2
}

func parseHotkey(_ spec: String) -> ([Modifier], KeyName) {
    let parts = spec.split(separator: "+").map(String.init)
    guard let last = parts.last, let key = KeyName(last) else { fail("未知键名：\(spec)", code: 1) }
    var mods: [Modifier] = []
    for p in parts.dropLast() {
        guard let m = Modifier(name: p) else { fail("未知修饰键：\(p)", code: 1) }
        mods.append(m)
    }
    return (mods, key)
}

let opts = parseOptions(Array(CommandLine.arguments.dropFirst()))
guard let sub = opts.args.first else { print(usage); exit(1) }
let rest = Array(opts.args.dropFirst())
let log: ((String) -> Void)? = opts.verbose ? { print($0) } : nil

if sub == "list" {
    let all = DeviceDiscovery.allSerialDevices()
    if all.isEmpty { print("没有发现任何串口设备。") }
    for d in all { print((d.looksLikeCU2 ? "[CU2] " : "      ") + d.description) }
    exit(0)
}
if sub == "help" || sub == "--help" || sub == "-h" { print(usage); exit(0) }

do {
    let session = try CU2Session.open(serial: opts.device, path: opts.path, log: log)
    defer { session.close() }

    if opts.delay > 0 {
        print("等待 \(opts.delay) 秒，请把焦点切到测试目标…")
        Thread.sleep(forTimeInterval: opts.delay)
    }

    switch sub {
    case "ping":
        print("设备：\(session.connection.device)")
        for (k, v) in session.firmwareInfo.sorted(by: { $0.key < $1.key }) { print("  \(k): \(v)") }

    case "type":
        guard let text = rest.first else { fail("type 需要文本参数", code: 1) }
        try session.typeText(text.replacingOccurrences(of: "\\n", with: "\n"))
        print("已输入 \(text.count) 个字符（completed 仅表示 USB 发送完成，请在目标 App 中核对）")

    case "key":
        guard let name = rest.first, let key = KeyName(name) else { fail("未知键名：\(rest.first ?? "")", code: 1) }
        let mods = rest.dropFirst().map { n -> Modifier in
            guard let m = Modifier(name: n) else { fail("未知修饰键：\(n)", code: 1) }
            return m
        }
        try session.pressKey(key, modifiers: mods)
        print("已按下并释放 \(mods.map(\.rawValue).joined(separator: "+"))\(mods.isEmpty ? "" : "+")\(key)")

    case "hotkey":
        guard let spec = rest.first else { fail("hotkey 需要组合，例如 GUI+V", code: 1) }
        let (mods, key) = parseHotkey(spec)
        try session.hotkey(mods, key)
        print("已发送快捷键 \(mods.map(\.rawValue).joined(separator: "+"))+\(key)")

    case "move":
        guard rest.count >= 2, let dx = Int(rest[0]), let dy = Int(rest[1]) else { fail("move 需要 dx dy", code: 1) }
        try session.moveMouse(dx: dx, dy: dy)
        print("已移动 dx=\(dx) dy=\(dy)")

    case "click":
        var button = MouseButton.left
        var count = 1
        var it = rest.makeIterator()
        while let a = it.next() {
            if a == "--count" { count = Int(it.next() ?? "") ?? 0 } else if let b = MouseButton(name: a) { button = b } else { fail("未知参数：\(a)", code: 1) }
        }
        try session.click(button, count: count)
        print("已点击 \(button.rawValue) ×\(count)")

    case "down", "up":
        guard let name = rest.first, let button = MouseButton(name: name) else { fail("\(sub) 需要按钮名 left/right/middle", code: 1) }
        if sub == "down" { try session.mouseDown(button) } else { try session.mouseUp(button) }
        print("已\(sub == "down" ? "按住" : "松开") \(button.rawValue)")

    case "scroll":
        guard let dyStr = rest.first, let dy = Int(dyStr) else { fail("scroll 需要 dy", code: 1) }
        let dx = rest.count > 1 ? Int(rest[1]) ?? 0 : 0
        try session.scroll(dx: dx, dy: dy)
        print("已滚动 dy=\(dy) dx=\(dx)")

    case "release":
        try session.releaseAll()
        print("已释放全部按键与鼠标按钮")

    case "raw":
        guard let line = rest.first else { fail("raw 需要一行 JSON", code: 1) }
        session.connection.log = { print($0) }
        let messages = try session.connection.sendRaw(line)
        print("收到 \(messages.count) 条消息")
    case "demo-mouse":
        for (dx, dy) in [(100, 0), (0, 100), (-100, 0), (0, -100)] {
            try session.moveMouse(dx: dx, dy: dy)
            Thread.sleep(forTimeInterval: 0.3)
        }
        print("鼠标应已画出一个正方形并回到原位")

    default:
        fail("未知子命令：\(sub)\n\n\(usage)", code: 1)
    }
} catch {
    fail("错误：\(error.localizedDescription)", code: exitCode(for: error))
}
