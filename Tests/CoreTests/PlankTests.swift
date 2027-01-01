import XCTest
@testable import StepCore

/// Still feet on wooden planks, in the size of a camera picture, while the picture
/// jumps by whole pixels. Thin lines and sharp edges may not look like a step.
final class PlankTests: XCTestCase {
    let W = 540, H = 960
    private lazy var floor: [Float] = {
        var dice = Dice("wood")
        var f = [Float](repeating: 0.68, count: W * H)
        func fill(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ g: Double, _ a: Double = 1) {
            let (x0, x1) = (max(0, Int(x.rounded())), min(W, Int((x + w).rounded()))), (y0, y1) = (max(0, Int(y.rounded())), min(H, Int((y + h).rounded())))
            guard x0 < x1, y0 < y1 else { return }
            for yy in y0..<y1 { for xx in x0..<x1 { f[yy * W + xx] = f[yy * W + xx] * Float(1 - a) + Float(g * a) } }
        }
        for i in 0..<5 {
            let x = Double(i) * 118 - 20
            fill(x, 0, 116, 960, 0.62 + 0.1 * dice.roll())
            fill(x + 116, 0, 2, 960, 0.34)
            fill(x, dice.roll() * 960, 116, 2, 0.34)
        }
        for _ in 0..<420 { let g = 0.5 + 0.3 * dice.roll(); fill(dice.roll() * 540, dice.roll() * 960, 1 + 2 * dice.roll(), 12 + 50 * dice.roll(), g, 0.6) }
        return f
    }()
    private func picture(_ lift: [Double], _ time: Double) -> [UInt8] {
        let ox = (2.5 * sin(time * 1.7)).rounded(), oy = (3 * sin(time * 1.1)).rounded(), w = 540.0, h = 960.0
        var out = [UInt8](repeating: 0, count: W * H)
        let floor = floor, W = W, H = H
        out.withUnsafeMutableBufferPointer { o in
            let p = Box(o.baseAddress!)
            DispatchQueue.concurrentPerform(iterations: H) { line in
                for c in 0..<W {
                    var sum: Float = 0
                    for q in 0..<2 {
                        let px = Double(c) + 0.25 + 0.5 * Double(q), py = 960 - Double(line) - 0.25 - 0.5 * Double(q)
                        let fx = max(0, min(538.99, (px - ox + 6) / 552 * 540 - 0.5)), fy = max(0, min(958.99, (py - oy + 6) / 972 * 960 - 0.5))
                        let ix = Int(fx), iy = Int(fy), a = Float(fx - Double(ix)), b = Float(fy - Double(iy)), k = iy * 540 + ix
                        var v = (floor[k] * (1 - a) + floor[k + 1] * a) * (1 - b) + (floor[k + 540] * (1 - a) + floor[k + 541] * a) * b
                        let x = px - ox, y = py - oy
                        func round(_ x0: Double, _ y0: Double, _ rw: Double, _ rh: Double, _ r: Double) -> Bool {
                            let dx = max(x0 + r - x, x - (x0 + rw - r), 0), dy = max(y0 + r - y, y - (y0 + rh - r), 0)
                            return dx * dx + dy * dy <= r * r
                        }
                        let i = x < 270 ? 0 : 1
                        let up = lift[i], m = w * (i == 0 ? 0.27 : 0.73), big = 1 + 0.1 * up, toe = h * (0.60 + 0.085 * up)
                        let ex = (x - m) / (w * 0.10), ey = (y - h * 0.46) / (h * 0.13)
                        if ex * ex + ey * ey <= 1 { v = 0.40 }
                        if round(m - w * 0.088 * big, toe - h * 0.25 * big, w * 0.176 * big, h * 0.25 * big, w * 0.085) { v = 0.14 }
                        for n in 0..<3 { let y0 = toe - h * (0.10 + 0.022 * Double(n)); if x >= m - w * 0.035, x <= m + w * 0.035, y >= y0, y <= y0 + h * 0.007 { v = 0.88 } }
                        if round(m - w * 0.125 * big, -h * 0.1, w * 0.25 * big, toe - h * 0.16 + h * 0.1, w * 0.11) { v = 0.30 }
                        sum += v
                    }
                    p.value[line * W + c] = UInt8(sum / 2 * 255)
                }
            }
        }
        return out
    }
    func testStillFeetStayStill() {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../StepSync/Core/sync.json").standardized
        let motion = Motion(sync: Sync(contentsOf: url)), steps = [(6.0, 0), (7.0, 1), (8.0, 1), (9.0, 0)]
        var gray = Gray(), seen: [(Double, Int)] = [], t = 0.0
        while t < 10 {
            var lift = [0.0, 0.0]
            for (s, f) in steps where t < s && t > s - 0.28 { lift[f] = sin((t - s + 0.28) / 0.28 * .pi) }
            picture(lift, t + 100).withUnsafeBufferPointer { gray.shrink($0.baseAddress!, W, H, row: W) }
            let r = motion.update(gray: gray.pixels, time: t * 1000)
            for (i, f) in r.feet.enumerated() where f.started && f.fresh { seen.append((t, i)) }
            t += 1.0 / 30
        }
        XCTAssertEqual(seen.map(\.1), steps.map(\.1), "\(seen)")
    }
    func testKeepsTheBrightness() {
        var gray = Gray()
        let (w, h) = (720, 1280), flat = [UInt8](repeating: 137, count: w * h)
        flat.withUnsafeBufferPointer { gray.shrink($0.baseAddress!, w, h, row: w) }
        XCTAssertEqual(gray.pixels.count % Motion.width, 0)
        for v in gray.pixels { XCTAssertEqual(v, 137, accuracy: 0.01) }
    }
}
struct Box: @unchecked Sendable { let value: UnsafeMutablePointer<UInt8>; init(_ v: UnsafeMutablePointer<UInt8>) { value = v } }
