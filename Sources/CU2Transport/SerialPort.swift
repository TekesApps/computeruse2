import Darwin
import Foundation

public enum SerialError: LocalizedError {
    case openFailed(String, Int32)
    case configureFailed(String, Int32)
    case writeFailed(Int32)
    case readFailed(Int32)
    case closed

    public var errorDescription: String? {
        switch self {
        case .openFailed(let p, let e): return "打开串口失败 \(p)：\(String(cString: strerror(e)))"
        case .configureFailed(let p, let e): return "配置串口失败 \(p)：\(String(cString: strerror(e)))"
        case .writeFailed(let e): return "串口写失败：\(String(cString: strerror(e)))"
        case .readFailed(let e): return "串口读失败：\(String(cString: strerror(e)))"
        case .closed: return "串口已关闭"
        }
    }
}

/// POSIX 串口：独占打开、raw 模式、带超时读。USB CDC 不关心波特率，但仍设为 115200 以便驱动接受。
public final class SerialPort {
    public let path: String
    private var fd: Int32 = -1

    public init(path: String) throws {
        self.path = path
        let fd = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { throw SerialError.openFailed(path, errno) }
        self.fd = fd

        // 独占，避免两个控制端同时操作同一块板
        if ioctl(fd, TIOCEXCL) == -1 { let e = errno; close(fd); throw SerialError.configureFailed(path, e) }
        // 打开成功后转为阻塞模式，读超时用 poll 控制
        if fcntl(fd, F_SETFL, 0) == -1 { let e = errno; close(fd); throw SerialError.configureFailed(path, e) }

        var tio = termios()
        if tcgetattr(fd, &tio) == -1 { let e = errno; close(fd); throw SerialError.configureFailed(path, e) }
        cfmakeraw(&tio)
        cfsetspeed(&tio, speed_t(B115200))
        tio.c_cflag |= tcflag_t(CLOCAL | CREAD)
        tio.c_cflag &= ~tcflag_t(CRTSCTS)
        // VMIN=0/VTIME=0 配合 poll
        withUnsafeMutablePointer(to: &tio.c_cc) { cc in
            cc.withMemoryRebound(to: cc_t.self, capacity: Int(NCCS)) { p in
                p[Int(VMIN)] = 0
                p[Int(VTIME)] = 0
            }
        }
        if tcsetattr(fd, TCSANOW, &tio) == -1 { let e = errno; close(fd); throw SerialError.configureFailed(path, e) }
        // 只清输出；输入不能清——固件在 DTR 置位后立刻发 ready 事件，TCIFLUSH 会把它冲掉
        tcflush(fd, TCOFLUSH)
    }

    deinit { closePort() }

    public var isOpen: Bool { fd >= 0 }

    public func closePort() {
        guard fd >= 0 else { return }
        // 关闭时驱动撤销 DTR，固件据此清队列并释放按键
        close(fd)
        fd = -1
    }

    public func write(_ data: Data) throws {
        guard fd >= 0 else { throw SerialError.closed }
        try data.withUnsafeBytes { (buf: UnsafeRawBufferPointer) in
            var offset = 0
            while offset < buf.count {
                let n = Darwin.write(fd, buf.baseAddress! + offset, buf.count - offset)
                if n < 0 {
                    if errno == EINTR || errno == EAGAIN { continue }
                    throw SerialError.writeFailed(errno)
                }
                offset += n
            }
        }
    }

    /// 最多等待 timeout 秒读取一次；超时返回空 Data。
    public func read(timeout: TimeInterval) throws -> Data {
        guard fd >= 0 else { throw SerialError.closed }
        var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ms = Int32(max(0, timeout * 1000))
        let r = poll(&pfd, 1, ms)
        if r < 0 {
            if errno == EINTR { return Data() }
            throw SerialError.readFailed(errno)
        }
        if r == 0 { return Data() }
        if pfd.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0, pfd.revents & Int16(POLLIN) == 0 {
            throw SerialError.closed
        }
        var buffer = [UInt8](repeating: 0, count: 4096)
        let n = Darwin.read(fd, &buffer, buffer.count)
        if n < 0 {
            if errno == EAGAIN || errno == EINTR { return Data() }
            throw SerialError.readFailed(errno)
        }
        if n == 0 { throw SerialError.closed }   // 设备拔出
        return Data(buffer[0..<n])
    }
}
