import Carbon
import Foundation

/// macOS 键盘输入源：HID 键盘报告经过当前输入法才变成字符，中文拼音会把 "aaa" 变成 "啊啊啊"。
/// `type` 前必须切到 ABC（US 布局）。TIS API 不需要任何权限。
public enum InputSource {
    public static let abcID = "com.apple.keylayout.ABC"
    public static let usID = "com.apple.keylayout.US"

    public static func currentID() -> String? {
        guard let src = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return id(of: src)
    }

    private static func id(of src: TISInputSource) -> String? {
        guard let ptr = TISGetInputSourceProperty(src, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    /// 是否是纯键盘布局（非输入法）。布局下按键即字符。
    public static func currentIsKeyboardLayout() -> Bool {
        guard let src = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyInputSourceType) else { return false }
        let type = Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
        return type == (kTISTypeKeyboardLayout as String)
    }

    /// 切换到指定输入源 ID；找不到返回 false。
    @discardableResult
    public static func select(id target: String) -> Bool {
        let filter = [kTISPropertyInputSourceID as String: target] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource],
              let src = list.first else { return false }
        return TISSelectInputSource(src) == noErr
    }

    /// 切到 ABC（或 US）布局，返回之前的输入源 ID 以便恢复；已经是布局则返回 nil 表示无需恢复。
    public static func ensureASCIILayout() -> String? {
        if currentIsKeyboardLayout() { return nil }
        let previous = currentID()
        if !select(id: abcID) { _ = select(id: usID) }
        // 切换是异步生效的，给系统一点时间
        Thread.sleep(forTimeInterval: 0.15)
        return previous
    }

    public static func restore(_ previous: String?) {
        guard let previous else { return }
        select(id: previous)
    }
}
