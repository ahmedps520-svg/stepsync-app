import XCTest
@testable import StepCore

/// A patterned floor with two shoes, seen from above by a hand that shakes.
final class MotionTests: XCTestCase {
    private let w = 160, h = 214
    private lazy var floor: [Float] = {
        var dice = Dice("floor")
        let coarse = (0..<(64 * 64)).map { _ in Float(dice.roll()) }
        return (0..<(400 * 400)).map { i in
            let x = Float(i % 400) / 9, y = Float(i / 400) / 9, x0 = Int(x), y0 = Int(y), fx = x - Float(x0), fy = y - Float(y0)
            func at(_ a: Int, _ b: Int) -> Float { coarse[(b % 64) * 64 + a % 64] }
            let top = at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx, low = at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx
            return 70 + 90 * (top * (1 - fy) + low * fy)
        }
    }()
    /// `lift` from 0 to 1 for each foot.
    private func picture(_ lift: [Double], shake: (Double, Double)) -> [Float] {
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let fx = Double(x) + shake.0 + 100, fy = Double(y) + shake.1 + 100
                let ix = Int(fx), iy = Int(fy), a = Float(fx - Double(ix)), b = Float(fy - Double(iy)), at = iy * 400 + ix
                var v = (floor[at] * (1 - a) + floor[at + 1] * a) * (1 - b) + (floor[at + 400] * (1 - a) + floor[at + 401] * a) * b
                for (i, center) in [45.0, 115.0].enumerated() {
                    let size = 1 + 0.22 * lift[i], cy = 125 - 26 * lift[i]
                    let dx = (fx - 100 - center) / (19 * size), dy = (fy - 100 - cy) / (46 * size)
                    let d = dx * dx + dy * dy
                    if d < 1 { v = 215 - 120 * Float(d) * (dy > 0.3 ? 1.3 : 0.6) + (abs(dy + 0.2).truncatingRemainder(dividingBy: 0.25) < 0.07 && abs(dx) < 0.4 ? -90 : 0) }
                }
                out[y * w + x] = v
            }
        }
        return out
    }
    private func play(_ steps: [(Double, Int)], seconds: Double, sync: Bool) -> [(Double, Int)] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../StepSync/Core/sync.json").standardized
        let motion = Motion(sync: sync ? Sync(contentsOf: url) : nil)
        var seen: [(Double, Int)] = [], t = 0.0
        while t < seconds {
            var lift = [0.0, 0.0]
            for (at, foot) in steps where t > at && t < at + 0.36 { lift[foot] = sin((t - at) / 0.36 * .pi) }
            let shake = (1.6 * sin(t * 2.3) + 0.5 * sin(t * 11), 1.3 * sin(t * 1.7 + 1) + 0.4 * sin(t * 13))
            let r = motion.update(gray: picture(lift, shake: shake), time: t * 1000)
            for (i, f) in r.feet.enumerated() where f.started && f.fresh { seen.append((t, i)) }
            t += 1.0 / 30
        }
        return seen
    }

    func testSeesEveryStepOnTheRightSide() {
        let steps = (0..<14).map { (2.0 + 0.7 * Double($0), [0, 1, 1, 0, 1, 0, 0][$0 % 7]) }
        for sync in [false, true] {
            let seen = play(steps, seconds: 12.5, sync: sync)
            let caught = steps.filter { s in seen.contains { $0.1 == s.1 && $0.0 > s.0 - 0.05 && $0.0 < s.0 + 0.4 } }.count
            XCTAssertGreaterThanOrEqual(caught, 13, "Sync \(sync)")
            XCTAssertLessThanOrEqual(seen.count - caught, 2, "Sync \(sync)")
        }
    }
    /// A moving phone looks like a step now and then. Those cost no points, but
    /// they must stay rare.
    func testAShakingHandRarelyLooksLikeAStep() {
        XCTAssertLessThanOrEqual(play([], seconds: 24, sync: true).count, 6)
    }
}
