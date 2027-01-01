import Foundation

/// A small network that learned what a step looks like.
///
/// It watches how the movement on each side behaves over the last third of a
/// second. When it recognizes a step, `Motion` asks for less movement on that
/// side. It can only make a step easier, never swallow one.
final class Sync {
    struct Model: Codable {
        struct Layer: Codable {
            var w: [[Float]]
            var b: [Float]
        }
        var mean: [Float]
        var scale: [Float]
        var layers: [Layer]
    }
    private static let features = 18
    private static let moments = 10
    private static let spacing = 33.0

    private(set) var sure = [0.0, 0.0]
    private let mean: [Float], scale: [Float]
    private let layers: [(w: [Float], b: [Float], inputs: Int)]
    private var past: [(time: Double, seen: [[Float]])] = []
    private var cells: [Float] = []

    init(_ model: Model) {
        mean = model.mean
        scale = model.scale
        layers = model.layers.map { ($0.w.flatMap { $0 }, $0.b, $0.w[0].count) }
    }
    convenience init?(contentsOf url: URL?) {
        guard let url, let data = try? Data(contentsOf: url), let model = try? JSONDecoder().decode(Model.self, from: data) else { return nil }
        self.init(model)
    }

    func reset() {
        past = []
        cells = []
        sure = [0, 0]
    }

    private static func ln(_ v: Double) -> Float { Float(log1p(max(0, v))) }

    private func describe(_ motion: Motion, _ sides: [Motion.Side], _ scale: Double) -> [[Float]] {
        guard let map = motion.map else { return [[], []] }
        struct Own { var sum = 0.0, top = 0.0, area = 0.0, kept = 0.0 }
        var own = [Own(), Own()]
        let known = cells.count == map.cells.count
        for (i, v) in map.cells.enumerated() {
            let side = (Double(i % map.columns) + 0.5) / Double(map.columns) > motion.divider ? 1 : 0
            own[side].sum += Double(v)
            own[side].top = max(own[side].top, Double(v))
            if v > 0.3 { own[side].area += 1 }
            // A foot is still in the same place a moment later. Noise is not.
            if known { own[side].kept += Double(min(v, cells[i])) }
        }
        let p = motion.pose
        let shared = [
            Self.ln(scale * (p[0] * p[0] + p[1] * p[1]).squareRoot()),
            Self.ln(40 * scale * abs(p[2])),
            Self.ln(40 * scale * abs(p[3])),
            Self.ln(5 * abs(p[4]) + abs(p[5]) / 10),
        ]
        return (0...1).map { i in
            let s = motion.sides[i], o = 1 - i, side = sides[i]
            let far = side.all > 0.2 ? max(-1, min(3, 4 * (i == 1 ? 1 : -1) * (side.x / side.all - motion.divider))) : 0
            return [
                Self.ln(scale * side.all), Self.ln(scale * side.level), Self.ln(s.level), Self.ln(scale * own[i].sum),
                Float(own[i].top), Self.ln(own[i].area), Float(own[i].sum > 0.05 ? own[i].kept / own[i].sum : 0),
                Float(max(0, min(2, s.calm))), Float(far), Float(side.all > 0.2 ? 2 * (side.y / side.all) - 1 : 0),
                Self.ln(scale * sides[o].all), Self.ln(scale * sides[o].level), Self.ln(motion.sides[o].level), Float(own[o].top),
            ] + shared
        }
    }

    func update(_ motion: Motion, _ sides: [Motion.Side], _ scale: Double, _ time: Double) {
        let seen = describe(motion, sides, scale)
        cells = motion.map?.cells ?? []
        past.append((time, seen))
        past.removeAll { time - $0.time > Double(Self.moments) * Self.spacing + 60 }
        sure = (0...1).map { judge(window($0, time)) }
    }

    /// The same distance between two moments, whatever the frame rate.
    private func window(_ side: Int, _ time: Double) -> [Float] {
        let n = Self.features
        var out = [Float](repeating: 0, count: Self.moments * n)
        for m in 0..<Self.moments {
            let at = time - Double(m) * Self.spacing
            var i = past.count - 1
            while i > 0, past[i].time > at { i -= 1 }
            let a = past[i]
            let b = i + 1 < past.count ? past[i + 1] : a
            let k = b.time == a.time ? 0 : Float(max(0, min(1, (at - a.time) / (b.time - a.time))))
            for f in 0..<n { out[m * n + f] = a.seen[side][f] * (1 - k) + b.seen[side][f] * k }
        }
        return out
    }

    private func judge(_ input: [Float]) -> Double {
        var x = input.enumerated().map { ($1 - mean[$0 % Self.features]) * scale[$0 % Self.features] }
        for (n, layer) in layers.enumerated() {
            x = layer.b.indices.map { r in
                var sum = layer.b[r]
                for i in 0..<layer.inputs { sum += layer.w[r * layer.inputs + i] * x[i] }
                return n == layers.count - 1 ? sum : max(0, sum)
            }
        }
        return 1 / (1 + exp(-Double(x[0])))
    }
}
