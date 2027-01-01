import CoreGraphics
import CoreVideo
import Foundation

/// Drawn feet on a wooden floor, for the simulator, which has no camera. The
/// pictures go the same way as those of a real one.
final class PretendFeet {
    static let width = 540, height = 960
    private var buffers: [CVPixelBuffer] = []
    private var turn = 0
    private let floor: CGImage?

    init() {
        let (w, h) = (Self.width, Self.height)
        for _ in 0..<4 {
            var b: CVPixelBuffer?
            let want = [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferMetalCompatibilityKey: true] as [CFString: Any]
            CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, want as CFDictionary, &b)
            if let b { buffers.append(b) }
        }
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        var dice = Dice("wood")
        c?.setFillColor(gray: 0.68, alpha: 1)
        c?.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for i in 0..<5 {
            let x = CGFloat(i) * 118 - 20
            c?.setFillColor(gray: 0.62 + 0.1 * dice.roll(), alpha: 1)
            c?.fill(CGRect(x: x, y: 0, width: 116, height: CGFloat(h)))
            c?.setFillColor(gray: 0.34, alpha: 1)
            c?.fill(CGRect(x: x + 116, y: 0, width: 2, height: CGFloat(h)))
            c?.fill(CGRect(x: x, y: CGFloat(dice.roll() * Double(h)), width: 116, height: 2))
        }
        for _ in 0..<420 {
            c?.setFillColor(gray: 0.5 + 0.3 * dice.roll(), alpha: 0.6)
            c?.fill(CGRect(x: dice.roll() * Double(w), y: dice.roll() * Double(h), width: 1 + 2 * dice.roll(), height: 12 + 50 * dice.roll()))
        }
        floor = c?.makeImage()
    }

    /// Brown wood, red shoes and blue trousers. The step detection never sees it.
    private func color(_ b: CVPixelBuffer, _ lift: [Double]) {
        guard let plane = CVPixelBufferGetBaseAddressOfPlane(b, 1) else { return }
        let row = CVPixelBufferGetBytesPerRowOfPlane(b, 1), wide = Self.width / 2, high = Self.height / 2
        for y in 0..<high {
            let line = plane.advanced(by: y * row).assumingMemoryBound(to: UInt8.self)
            for x in 0..<wide {
                let i = x < wide / 2 ? 0 : 1, side = abs(Double(x) / Double(wide) - (i == 0 ? 0.27 : 0.73)), down = Double(y) / Double(high) - 0.40 + 0.085 * lift[i]
                let c: (UInt8, UInt8) = down > 0.16 && side < 0.13 ? (150, 118) : down > 0 && side < 0.09 ? (112, 176) : (104, 148)
                (line[2 * x], line[2 * x + 1]) = c
            }
        }
    }

    /// `lift` is how high each foot is, from 0 to 1. `time` moves the hand that
    /// holds the phone a little.
    func picture(_ lift: [Double], at time: Double) -> CVPixelBuffer? {
        guard !buffers.isEmpty, let floor else { return nil }
        turn = (turn + 1) % buffers.count
        let b = buffers[turn], w = CGFloat(Self.width), h = CGFloat(Self.height)
        CVPixelBufferLockBaseAddress(b, [])
        defer { CVPixelBufferUnlockBaseAddress(b, []) }
        color(b, lift)
        guard let base = CVPixelBufferGetBaseAddressOfPlane(b, 0),
            let c = CGContext(data: base, width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(b, 0), space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        // The floor is a picture, which only moves by whole pixels. Without
        // rounding, the feet would slide across it and look like small steps.
        c.translateBy(x: (2.5 * sin(time * 1.7)).rounded(), y: (3 * sin(time * 1.1)).rounded())
        c.draw(floor, in: CGRect(x: -6, y: -6, width: w + 12, height: h + 12))
        for i in 0...1 {
            let up = CGFloat(max(0, min(1, lift[i]))), x = w * (i == 0 ? 0.27 : 0.73), big = 1 + 0.1 * up
            // From the top of the picture down, which is where the toes point.
            let toe = h * (0.60 + 0.085 * up)
            c.setFillColor(gray: 0.40, alpha: 1)  // a shadow
            c.fillEllipse(in: CGRect(x: x - w * 0.10, y: h * 0.33, width: w * 0.20, height: h * 0.26))
            c.setFillColor(gray: 0.14, alpha: 1)
            c.addPath(CGPath(roundedRect: CGRect(x: x - w * 0.088 * big, y: toe - h * 0.25 * big, width: w * 0.176 * big, height: h * 0.25 * big), cornerWidth: w * 0.085, cornerHeight: w * 0.085, transform: nil))
            c.fillPath()
            c.setFillColor(gray: 0.88, alpha: 1)  // laces
            for n in 0..<3 { c.fill(CGRect(x: x - w * 0.035, y: toe - h * (0.10 + 0.022 * CGFloat(n)), width: w * 0.07, height: h * 0.007)) }
            c.setFillColor(gray: 0.30, alpha: 1)  // the leg
            c.addPath(CGPath(roundedRect: CGRect(x: x - w * 0.125 * big, y: -h * 0.1, width: w * 0.25 * big, height: toe - h * 0.16 + h * 0.1), cornerWidth: w * 0.11, cornerHeight: w * 0.11, transform: nil))
            c.fillPath()
        }
        return b
    }
}

/// When the drawn feet step: a little before each tile they land on it.
struct Dance: Sendable {
    var steps: [(time: Double, foot: Int)] = []  // in seconds of the song
    /// Host time minus time of the song.
    var shift = 0.0

    init() {}
    init(steps: [(time: Double, foot: Int)], shift: Double) { (self.steps, self.shift) = (steps, shift) }
    /// Steps on every tile, shuffles where the song wants it and freezes otherwise.
    init(_ chart: Chart, shift: Double) {
        self.shift = shift
        steps = chart.notes.map { ($0.time, $0.foot.rawValue) }
        for z in chart.zones where z.kind == .shuffle {
            for i in 1...max(1, Int((z.to - z.from) / 0.36)) { steps.append((z.from + 0.36 * Double(i), i % 2)) }
        }
        steps.sort { $0.time < $1.time }
    }

    func lift(at host: Double) -> [Double] {
        var up = [0.0, 0.0]
        let time = host - shift, rise = 0.28
        for s in steps {
            if s.time - rise > time { break }
            if time < s.time { up[s.foot] = sin((time - s.time + rise) / rise * .pi) }
        }
        return up
    }
}
