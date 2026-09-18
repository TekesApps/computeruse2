import CoreGraphics

/// 生成一条从 from 到 to 的自然鼠标路径：三次贝塞尔曲线（控制点沿垂直方向随机偏移）
/// + 中间点小幅抖动 + ease-in-out 时间参数（两端路点更密 → 起步和收尾更慢）。
///
/// 目的：让 cu2_mouse_move_to 走曲线而不是匀速直线，从而更可靠地触发沿途的 hover/mouseenter，
/// 并让移动看起来自然。**不针对、也不对着任何机器人检测调参或验证。**
/// 纯函数，RNG 注入以便测试。
public enum MousePath {
    static func bezier(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ t: Double) -> CGPoint {
        let u = 1 - t
        let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
        return CGPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x,
                       y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
    }

    /// ease-in-out，使 i/n 均匀取值时曲线在两端采样更密。
    static func smoothstep(_ t: Double) -> Double { t * t * (3 - 2 * t) }

    /// 返回不含起点、以 to 精确结尾的路点序列（终点不抖动，保证落点准确）。
    /// - steps: 路点数（≥1）；- curviness: 曲率占直线长度的比例；- jitter: 每个中间点的像素抖动幅度。
    public static func waypoints<R: RandomNumberGenerator>(
        from: CGPoint, to: CGPoint, steps: Int,
        curviness: Double = 0.12, jitter: Double = 1.5,
        using rng: inout R
    ) -> [CGPoint] {
        let n = max(1, steps)
        let dx = to.x - from.x, dy = to.y - from.y
        let len = (dx * dx + dy * dy).squareRoot()
        if len < 1 { return [to] }

        let px = -dy / len, py = dx / len   // 垂直单位向量
        func rand(_ mag: Double) -> Double { mag == 0 ? 0 : Double.random(in: -mag...mag, using: &rng) }

        // 两个控制点在直线 0.3 / 0.7 处，各自沿垂直方向随机偏移（独立取值，可同号可异号）。
        let amp = curviness * len
        let o1 = rand(amp), o2 = rand(amp)
        let c1 = CGPoint(x: from.x + dx * 0.3 + px * o1, y: from.y + dy * 0.3 + py * o1)
        let c2 = CGPoint(x: from.x + dx * 0.7 + px * o2, y: from.y + dy * 0.7 + py * o2)

        var pts: [CGPoint] = []
        pts.reserveCapacity(n)
        for i in 1...n {
            if i == n { pts.append(to); break }
            let t = smoothstep(Double(i) / Double(n))
            var p = bezier(from, c1, c2, to, t)
            p.x += rand(jitter)
            p.y += rand(jitter)
            pts.append(p)
        }
        return pts
    }
}
