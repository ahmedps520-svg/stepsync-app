import Foundation

/// Turns a camera picture into the small grey one the step detection works with.
struct Gray {
    private(set) var pixels: [Float] = []
    let width = Motion.width
    private var columns = Shares(), rows = Shares()

    /// A copy that is 160 wide. Every spot of the picture counts by how much of it
    /// lies in a pixel of the copy. Leaving some out makes sharp edges jitter,
    /// which looks like a small step.
    mutating func shrink(_ base: UnsafePointer<UInt8>, _ w: Int, _ h: Int, row: Int) {
        let width = width, height = (width * h / w + 4) / 8 * 8
        if pixels.count != width * height { pixels = [Float](repeating: 0, count: width * height) }
        if columns.size != w || columns.count != width { columns = Shares(w, width) }
        if rows.size != h || rows.count != height { rows = Shares(h, height) }
        let columns = columns, rows = rows, scale = Float(width * height) / Float(w * h)
        var out = [Float](), line = [Float](repeating: 0, count: width + 1)
        swap(&out, &pixels)
        out.withUnsafeMutableBufferPointer { out in
            line.withUnsafeMutableBufferPointer { line in
                columns.first.withUnsafeBufferPointer { first in
                    columns.share.withUnsafeBufferPointer { share in
                        for i in 0..<width * height { out[i] = 0 }
                        for y in 0..<h {
                            let from = base + y * row
                            for x in 0...width { line[x] = 0 }
                            for x in 0..<w {
                                let v = Float(from[x]), part = v * share[x], at = first[x]
                                line[at] += part
                                line[at + 1] += v - part
                            }
                            let at = rows.first[y], part = rows.share[y] * scale, rest = scale - part
                            for x in 0..<width { out[at * width + x] += part * line[x] }
                            if rest > 0, at + 1 < height { for x in 0..<width { out[(at + 1) * width + x] += rest * line[x] } }
                        }
                    }
                }
            }
        }
        pixels = out
    }

    /// Which pixel of the copy each spot falls into, and how much of it. The rest
    /// belongs to the next one.
    private struct Shares {
        var size = 0, count = 0
        var first: [Int] = [], share: [Float] = []
        init() {}
        init(_ size: Int, _ count: Int) {
            (self.size, self.count) = (size, count)
            for i in 0..<size {
                let a = Double(i) * Double(count) / Double(size), b = Double(i + 1) * Double(count) / Double(size)
                let at = min(count - 1, Int(a + 1e-9))
                first.append(at)
                share.append(at == count - 1 ? 1 : Float(max(0, min(1, (Double(at + 1) - a) / (b - a)))))
            }
        }
    }

    /// How bright the picture is on average, from 0 to 1.
    var brightness: Float {
        var sum: Float = 0, n: Float = 0
        for i in stride(from: 0, to: pixels.count, by: 7) {
            sum += pixels[i]
            n += 1
        }
        return sum / max(1, n) / 255
    }
}
