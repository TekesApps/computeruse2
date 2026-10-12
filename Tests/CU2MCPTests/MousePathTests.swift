import CoreGraphics
import XCTest
@testable import CU2MCP

/// 可复现 RNG（SplitMix64），让曲线测试确定化。
private struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

final class MousePathTests: XCTestCase {
    func testEndsExactlyAtTargetWithGivenCount() {
        var rng = SeededRNG(seed: 1)
        let to = CGPoint(x: 800, y: 400)
        let pts = MousePath.waypoints(from: .zero, to: to, steps: 12, using: &rng)
        XCTAssertEqual(pts.count, 12)
        XCTAssertEqual(pts.last!.x, to.x, accuracy: 0.0001)
        XCTAssertEqual(pts.last!.y, to.y, accuracy: 0.0001)   // 终点精确、不抖
    }

    func testZeroCurvinessAndJitterStaysOnLine() {
        var rng = SeededRNG(seed: 2)
        let from = CGPoint(x: 100, y: 100), to = CGPoint(x: 500, y: 300)
        let pts = MousePath.waypoints(from: from, to: to, steps: 10, curviness: 0, jitter: 0, using: &rng)
        // 控制点共线 → 曲线落在线段上；用叉积判断偏离
        for p in pts {
            let cross = (to.x - from.x) * (p.y - from.y) - (to.y - from.y) * (p.x - from.x)
            XCTAssertEqual(cross, 0, accuracy: 0.001)
        }
    }

    func testProgressIsMonotonicAlongLine() {
        var rng = SeededRNG(seed: 3)
        let from = CGPoint(x: 0, y: 0), to = CGPoint(x: 1000, y: 0)
        let pts = MousePath.waypoints(from: from, to: to, steps: 20, curviness: 0, jitter: 0, using: &rng)
        var last = 0.0
        for p in pts { XCTAssertGreaterThan(p.x, last - 0.001); last = p.x }
        XCTAssertEqual(pts.last!.x, 1000, accuracy: 0.001)
    }

    func testCurvedPathLeavesTheLineButStaysBounded() {
        var rng = SeededRNG(seed: 4)
        let from = CGPoint(x: 0, y: 0), to = CGPoint(x: 600, y: 0)
        let curviness = 0.12, jitter = 1.5
        let pts = MousePath.waypoints(from: from, to: to, steps: 16, curviness: curviness, jitter: jitter, using: &rng)
        let maxOffset = pts.dropLast().map { abs($0.y) }.max() ?? 0
        XCTAssertGreaterThan(maxOffset, 1, "曲线应偏离直线")
        let bound = curviness * 600 + jitter + 0.5
        XCTAssertLessThanOrEqual(maxOffset, bound, "偏移不应超过控制点幅度 + 抖动")
        for p in pts { XCTAssertTrue(p.x.isFinite && p.y.isFinite) }
    }

    func testDegenerateShortMoveReturnsTarget() {
        var rng = SeededRNG(seed: 5)
        let to = CGPoint(x: 0.3, y: 0.2)
        let pts = MousePath.waypoints(from: .zero, to: to, steps: 8, using: &rng)
        XCTAssertEqual(pts, [to])   // 距离 < 1，直接返回终点
    }

    func testOnScreenCheckUsesHalfOpenBounds() {
        let laptop = [CGRect(x: 0, y: 0, width: 1512, height: 982)]
        XCTAssertTrue(CU2Tools.isOnScreen(CGPoint(x: 0, y: 0), laptop))
        XCTAssertTrue(CU2Tools.isOnScreen(CGPoint(x: 1511, y: 981), laptop))
        XCTAssertFalse(CU2Tools.isOnScreen(CGPoint(x: 1512, y: 500), laptop))
        XCTAssertFalse(CU2Tools.isOnScreen(CGPoint(x: 1600, y: 900), laptop))   // 实测踩到的越界目标
        let dual = laptop + [CGRect(x: 1512, y: -458, width: 2560, height: 1440)]
        XCTAssertTrue(CU2Tools.isOnScreen(CGPoint(x: 1600, y: 900), dual))
    }
}
