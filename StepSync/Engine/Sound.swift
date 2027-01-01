import AVFoundation
import Foundation

/// Short effects, computed when the app starts.
enum Sound: CaseIterable {
    case perfect, great, good, miss, held, tap, back, count, go, fever, drop, star, freeze, shuffle, win, lose, level, heart

    private struct Mixer {
        var left: [Float], right: [Float]
        private var noise: UInt32 = 1
        static let hz: Float = 44100
        init(_ seconds: Float) {
            left = [Float](repeating: 0, count: Int(seconds * Self.hz))
            right = left
        }
        /// A tone that glides from one pitch to another and dies away.
        mutating func tone(_ from: Float, _ to: Float? = nil, at: Float = 0, length: Float, volume: Float, shape: Float = 0, pan: Float = 0, attack: Float = 0.002) {
            var phase: Float = 0
            let start = Int(at * Self.hz), count = min(Int(length * Self.hz), left.count - start)
            for i in 0..<max(0, count) {
                let t = Float(i) / Self.hz, k = t / length
                phase += (from + ((to ?? from) - from) * min(1, k * 2.5)) / Self.hz
                phase -= phase.rounded(.down)
                let s = sin(2 * .pi * phase)
                let v = (s + shape * (s > 0 ? 0.6 : -0.6)) * volume * min(1, t / attack) * exp(-5 * k) * (1 - k)
                left[start + i] += v * (1 - max(0, pan))
                right[start + i] += v * (1 + min(0, pan))
            }
        }
        mutating func hiss(at: Float = 0, length: Float, volume: Float, low: Float, high: Float, rising: Bool = false) {
            let start = Int(at * Self.hz), count = min(Int(length * Self.hz), left.count - start)
            var a: Float = 0, b: Float = 0
            for i in 0..<max(0, count) {
                noise = noise &* 1_664_525 &+ 1_013_904_223
                let x = Float(Int32(bitPattern: noise)) / Float(Int32.max), k = Float(i) / Float(count)
                let top = rising ? low + (high - low) * k : high
                a += (x - a) * min(1, 2 * .pi * top / Self.hz)
                b += (a - b) * min(1, 2 * .pi * low / Self.hz)
                let v = (a - b) * volume * (rising ? k * k : exp(-6 * k) * (1 - k)) * min(1, Float(i) / 40)
                left[start + i] += v
                right[start + i] += v
            }
        }
    }

    func render(_ format: AVAudioFormat) -> AVAudioPCMBuffer? {
        var m: Mixer
        switch self {
        case .perfect:
            m = Mixer(0.30)
            m.hiss(length: 0.05, volume: 0.55, low: 1800, high: 9000)
            m.tone(190, 62, length: 0.11, volume: 0.50)
            m.tone(1568, length: 0.28, volume: 0.15, pan: -0.3)
            m.tone(2349, at: 0.018, length: 0.26, volume: 0.12, pan: 0.3)
        case .great:
            m = Mixer(0.20)
            m.hiss(length: 0.05, volume: 0.45, low: 1500, high: 7000)
            m.tone(180, 64, length: 0.10, volume: 0.45)
            m.tone(1568, length: 0.16, volume: 0.09)
        case .good:
            m = Mixer(0.14)
            m.hiss(length: 0.04, volume: 0.30, low: 1000, high: 4500)
            m.tone(165, 66, length: 0.10, volume: 0.40)
        case .miss:
            m = Mixer(0.20)
            m.tone(150, 78, length: 0.18, volume: 0.26, shape: 0.3)
        case .held:
            m = Mixer(0.40)
            m.tone(1175, length: 0.3, volume: 0.13, pan: -0.3)
            m.tone(1760, at: 0.05, length: 0.34, volume: 0.13, pan: 0.3)
        case .tap:
            m = Mixer(0.09)
            m.tone(880, 1320, length: 0.08, volume: 0.17)
            m.hiss(length: 0.02, volume: 0.18, low: 2500, high: 9000)
        case .back:
            m = Mixer(0.11)
            m.tone(990, 590, length: 0.10, volume: 0.15)
        case .count:
            m = Mixer(0.20)
            m.tone(784, length: 0.18, volume: 0.26, shape: 0.15)
        case .go:
            m = Mixer(0.50)
            for (i, f) in [Float(1047), 1319, 1568].enumerated() { m.tone(f, at: 0.01 * Float(i), length: 0.46, volume: 0.15, pan: Float(i - 1) * 0.4) }
        case .fever:
            m = Mixer(1.1)
            m.hiss(length: 0.5, volume: 0.5, low: 300, high: 9000, rising: true)
            for (i, f) in [Float(523), 659, 784, 1047, 1319, 1568].enumerated() { m.tone(f, at: 0.06 * Float(i), length: 0.7, volume: 0.12, pan: i % 2 == 0 ? -0.4 : 0.4) }
            m.tone(110, 42, at: 0.45, length: 0.5, volume: 0.5)
        case .drop:
            m = Mixer(1.2)
            m.tone(120, 32, length: 1.1, volume: 0.65)
            m.hiss(length: 0.9, volume: 0.35, low: 400, high: 7000)
        case .star:
            m = Mixer(0.55)
            for (i, f) in [Float(1319), 1760, 2637].enumerated() { m.tone(f, at: 0.05 * Float(i), length: 0.4, volume: 0.15, pan: Float(i - 1) * 0.5) }
        case .freeze:
            m = Mixer(0.8)
            for (i, f) in [Float(2637), 2093, 3136, 2349, 3520].enumerated() { m.tone(f, at: 0.035 * Float(i), length: 0.5, volume: 0.07, pan: i % 2 == 0 ? -0.5 : 0.5) }
            m.hiss(length: 0.3, volume: 0.20, low: 4000, high: 14000)
        case .shuffle:
            m = Mixer(0.6)
            for i in 0..<6 { m.tone(440 * pow(2, Float(i) / 6), at: 0.05 * Float(i), length: 0.16, volume: 0.15, shape: 0.25, pan: i % 2 == 0 ? -0.5 : 0.5) }
        case .win:
            m = Mixer(1.5)
            for (i, f) in [Float(523), 659, 784, 1047].enumerated() {
                m.tone(f, at: 0.11 * Float(i), length: 1.0, volume: 0.16, shape: 0.12, pan: Float(i % 2) - 0.5)
                m.tone(f * 1.5, at: 0.11 * Float(i), length: 0.8, volume: 0.06)
            }
        case .lose:
            m = Mixer(0.9)
            for (i, f) in [Float(392), 330, 262].enumerated() { m.tone(f, f * 0.94, at: 0.15 * Float(i), length: 0.5, volume: 0.18, shape: 0.2) }
        case .level:
            m = Mixer(1.4)
            for (i, f) in [Float(659), 784, 988, 1319, 1568, 1976].enumerated() { m.tone(f, at: 0.07 * Float(i), length: 0.9, volume: 0.12, pan: i % 2 == 0 ? -0.5 : 0.5) }
        case .heart:
            m = Mixer(0.4)
            m.tone(92, 40, length: 0.2, volume: 0.9)
            m.tone(80, 38, at: 0.16, length: 0.2, volume: 0.55)
        }
        guard let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(m.left.count)), let out = b.floatChannelData else { return nil }
        b.frameLength = b.frameCapacity
        for i in m.left.indices {
            out[0][i] = tanh(m.left[i])
            out[1][i] = tanh(m.right[i])
        }
        return b
    }
}
