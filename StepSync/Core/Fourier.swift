import Foundation

/// A plain radix-2 Fourier transform for one window size.
struct Fourier {
    let size: Int
    private let window: [Float]
    private let cosines: [Float]
    private let sines: [Float]
    private let order: [Int]

    init(size: Int) {
        self.size = size
        window = (0..<size).map { Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(size))) }
        cosines = (0..<size / 2).map { Float(cos(2 * Double.pi * Double($0) / Double(size))) }
        sines = (0..<size / 2).map { Float(-sin(2 * Double.pi * Double($0) / Double(size))) }
        let bits = size.trailingZeroBitCount
        order = (0..<size).map { i in (0..<bits).reduce(0) { $0 | ((i >> $1) & 1) << (bits - 1 - $1) } }
    }

    /// Writes the magnitudes of `samples` from `start` on into `out`.
    func magnitudes(_ samples: UnsafeBufferPointer<Float>, from start: Int, into out: inout [Float], re: inout [Float], im: inout [Float]) {
        let n = size
        re.withUnsafeMutableBufferPointer { re in
            im.withUnsafeMutableBufferPointer { im in
                for i in 0..<n {
                    let k = start + order[i]
                    re[i] = k >= 0 && k < samples.count ? samples[k] * window[order[i]] : 0
                    im[i] = 0
                }
                var half = 1
                while half < n {
                    let stride = n / (2 * half)
                    var base = 0
                    while base < n {
                        for j in 0..<half {
                            let c = cosines[j * stride], s = sines[j * stride]
                            let a = base + j, b = a + half
                            let x = re[b] * c - im[b] * s, y = re[b] * s + im[b] * c
                            re[b] = re[a] - x
                            im[b] = im[a] - y
                            re[a] += x
                            im[a] += y
                        }
                        base += 2 * half
                    }
                    half *= 2
                }
                for i in 0..<n / 2 { out[i] = (re[i] * re[i] + im[i] * im[i]).squareRoot() }
            }
        }
    }
}
