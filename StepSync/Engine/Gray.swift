import CoreVideo
import Foundation

/// Turns a camera picture into the small grey one the step detection works with.
struct Gray {
    private(set) var pixels: [Float] = []
    let width = Motion.width

    /// The average of nine spots for each pixel of a copy that is 160 wide.
    mutating func shrink(_ image: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0)?.assumingMemoryBound(to: UInt8.self) else { return }
        let w = CVPixelBufferGetWidthOfPlane(image, 0), h = CVPixelBufferGetHeightOfPlane(image, 0), row = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        let width = width, height = (width * h / w + 4) / 8 * 8, dots = 3
        if pixels.count != width * height { pixels = [Float](repeating: 0, count: width * height) }
        func spots(_ size: Int, _ count: Int) -> [Int] { (0..<count * dots).map { min(size - 1, Int((Double($0) + 0.5) / Double(dots) * Double(size) / Double(count))) } }
        let columns = spots(w, width), rows = spots(h, height)
        pixels.withUnsafeMutableBufferPointer { out in
            for y in 0..<height {
                for x in 0..<width {
                    var sum = 0
                    for a in 0..<dots {
                        let line = base + rows[y * dots + a] * row
                        for b in 0..<dots { sum += Int(line[columns[x * dots + b]]) }
                    }
                    out[y * width + x] = Float(sum) / Float(dots * dots)
                }
            }
        }
    }

    /// The brightness of the wider surroundings, as a tiny picture. The print
    /// compares every spot with it, so that shadows across the floor stay paper.
    /// `spread` is how much the picture differs from it.
    func surroundings() -> (mean: [UInt8], columns: Int, rows: Int, spread: Float) {
        let height = max(1, pixels.count / width), columns = 12, rows = max(4, Int((Double(columns * height) / Double(width)).rounded()))
        func cell(_ x: Int, _ y: Int) -> Int { min(rows - 1, y * rows / height) * columns + x * columns / width }
        var cells = [Float](repeating: 0, count: columns * rows), count = cells
        for y in stride(from: 0, to: height, by: 2) {
            for x in stride(from: 0, to: width, by: 2) {
                let i = cell(x, y)
                cells[i] += pixels[y * width + x]
                count[i] += 1
            }
        }
        for i in cells.indices { cells[i] /= max(1, count[i]) }
        for _ in 0..<3 {
            let old = cells
            for y in 0..<rows {
                for x in 0..<columns {
                    var all: Float = 0, n: Float = 0
                    for j in max(0, y - 1)...min(rows - 1, y + 1) {
                        for i in max(0, x - 1)...min(columns - 1, x + 1) {
                            all += old[j * columns + i]
                            n += 1
                        }
                    }
                    cells[y * columns + x] = all / n
                }
            }
        }
        var spread: Float = 0, n: Float = 0
        for y in stride(from: 1, to: height, by: 4) {
            for x in stride(from: 1, to: width, by: 4) {
                spread += abs(pixels[y * width + x] - cells[cell(x, y)])
                n += 1
            }
        }
        return (cells.map { UInt8(max(0, min(255, $0))) }, columns, rows, spread / max(1, n) / 255)
    }
}
