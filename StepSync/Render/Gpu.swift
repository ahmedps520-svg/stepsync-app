import simd

typealias Color3 = SIMD3<Float>

// Keep these in step with Shaders.metal.
struct Vertex {
    var position: SIMD4<Float>
    var normal: SIMD4<Float>
}
struct Instance {
    enum Material: Float { case matte, tower, tile, light, crystal, crowd, metal, zone }
    var place: SIMD4<Float>
    var size: SIMD4<Float>
    var color: SIMD4<Float>
    var more: SIMD4<Float>

    init(_ at: Color3, _ half: Color3, _ color: Color3, glow: Float = 0, corner: Float = 0.05, turn: Float = 0, roll: Float = 0, pitch: Float = 0, material: Material = .matte, seed: Float = 0) {
        place = SIMD4(at, turn)
        size = SIMD4(half, corner)
        self.color = SIMD4(color, glow)
        more = SIMD4(material.rawValue, seed, roll, pitch)
    }
}
struct ShoePlace {
    var place: SIMD4<Float>
    var pose: SIMD4<Float>
}
struct Spark {
    enum Kind: Float { case soft = 0, star = 1, confetti = 2, beam = 3, glow = 10, ring = 11, print = 12 }
    var place: SIMD4<Float>
    var color: SIMD4<Float>
    var more: SIMD4<Float>
    init(_ kind: Kind, _ at: Color3, size: Float, _ color: Color3, stretch: Float = 1, turn: Float = 0, progress: Float = 0, side: Float = 1) {
        place = SIMD4(at, size)
        self.color = SIMD4(color, stretch)
        more = SIMD4(kind.rawValue, turn, progress, side)
    }
}
struct FrameData {
    var viewProjection = matrix_identity_float4x4
    var inverse = matrix_identity_float4x4
    var eye = SIMD4<Float>.zero
    var bend = SIMD4<Float>.zero
    var sound = SIMD4<Float>.zero
    var look = SIMD4<Float>.zero
    var top = SIMD4<Float>.zero
    var middle = SIMD4<Float>.zero
    var low = SIMD4<Float>.zero
    var sun = SIMD4<Float>.zero
    var fog = SIMD4<Float>.zero
    var light = SIMD4<Float>.zero
    var left = SIMD4<Float>.zero
    var right = SIMD4<Float>.zero
    var accent = SIMD4<Float>.zero
    var pads = SIMD4<Float>.zero
    var skin = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
}

struct Mesh {
    var vertices: [Vertex] = []
    var indices: [UInt16] = []

    mutating func add(_ position: Color3, _ normal: Color3, _ part: Float = 0) -> UInt16 {
        vertices.append(Vertex(position: SIMD4(position, part), normal: SIMD4(normal, 0)))
        return UInt16(vertices.count - 1)
    }
    mutating func quad(_ a: UInt16, _ b: UInt16, _ c: UInt16, _ d: UInt16) { indices += [a, b, c, a, c, d] }

    /// A ball whose eight parts can be pulled apart into a box.
    static func box(_ detail: Int = 4) -> Mesh {
        var m = Mesh()
        // Each face of a cube, bent onto the ball, with a double row at its middle.
        let steps = (0...detail).map { Float($0) / Float(detail) - 1 } + (0...detail).map { Float($0) / Float(detail) }
        for axis in 0..<3 {
            for end in [Float(-1), 1] {
                let start = UInt16(m.vertices.count)
                for (i, u) in steps.enumerated() {
                    for (j, v) in steps.enumerated() {
                        var n = Color3.zero
                        n[axis] = end
                        n[(axis + 1) % 3] = tan(u * .pi / 4)
                        n[(axis + 2) % 3] = tan(v * .pi / 4)
                        var sign = Color3.zero
                        sign[axis] = end
                        sign[(axis + 1) % 3] = i <= detail ? -1 : 1
                        sign[(axis + 2) % 3] = j <= detail ? -1 : 1
                        _ = m.add(sign, normalize(n))
                    }
                }
                let row = UInt16(steps.count)
                for i in 0..<row - 1 {
                    for j in 0..<row - 1 {
                        let a = start + i * row + j
                        if end > 0 { m.quad(a, a + row, a + row + 1, a + 1) } else { m.quad(a, a + 1, a + row + 1, a + row) }
                    }
                }
            }
        }
        return m
    }

    static func prism(_ sides: Int) -> Mesh {
        var m = Mesh()
        let ring = (0..<sides).map { i -> SIMD2<Float> in
            let a = (Float(i) + 0.5) / Float(sides) * 2 * .pi
            return SIMD2(cos(a), sin(a))
        }
        for i in 0..<sides {
            let a = ring[i], b = ring[(i + 1) % sides]
            let p = [Color3(a.x, -1, a.y), Color3(b.x, -1, b.y), Color3(b.x, 1, b.y), Color3(a.x, 1, a.y)].map { m.add($0, .zero) }
            m.quad(p[0], p[1], p[2], p[3])
            let t = [Color3(a.x, 1, a.y), Color3(b.x, 1, b.y), Color3(0, 1, 0)].map { m.add($0, .zero) }
            m.indices += t
        }
        return m
    }

    /// From -1 to 1 across and from 0 to -1 along.
    static func strip(_ rows: Int) -> Mesh {
        var m = Mesh()
        for i in 0...rows {
            let z = -pow(Float(i) / Float(rows), 1.6)
            _ = m.add(Color3(-1, 0, z), Color3(0, 1, 0))
            _ = m.add(Color3(1, 0, z), Color3(0, 1, 0))
        }
        for i in 0..<UInt16(rows) { m.quad(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) }
        return m
    }

    /// A right sneaker, one unit long, with the toes towards -z.
    /// Parts: 0 sole, 1 upper, 2 collar and tongue, 4 laces. The shader paints
    /// the stripes, the toe cap and the inside onto the upper.
    static func sneaker() -> Mesh {
        var m = Mesh()
        func lerp(_ keys: [(Float, Float)], _ t: Float) -> Float {
            guard let k = keys.firstIndex(where: { $0.0 >= t }), k > 0 else { return t <= keys[0].0 ? keys[0].1 : keys.last!.1 }
            let (a, b) = (keys[k - 1], keys[k])
            var f = (t - a.0) / (b.0 - a.0)
            f = f * f * (3 - 2 * f)
            return a.1 + (b.1 - a.1) * f
        }
        /// Closes the outline at both ends with a round curve.
        func round(_ t: Float, heel: Float, toe: Float) -> Float {
            let a = t < heel ? 1 - t / heel : 0, b = t > 1 - toe ? 1 - (1 - t) / toe : 0, k = max(a, b)
            return max(0, 1 - k * k).squareRoot()
        }
        // Half widths on the inner and the outer side, heel to toe.
        let inner: [(Float, Float)] = [(0, 0.125), (0.12, 0.135), (0.42, 0.115), (0.72, 0.165), (1, 0.150)]
        let outer: [(Float, Float)] = [(0, 0.125), (0.12, 0.140), (0.42, 0.155), (0.70, 0.205), (1, 0.150)]
        let height: [(Float, Float)] = [(0, 0.325), (0.08, 0.365), (0.24, 0.318), (0.40, 0.345), (0.62, 0.235), (0.80, 0.180), (1, 0.135)]
        let base: Float = 0.085
        func z(_ t: Float) -> Float { 0.5 - t }
        /// More rows where it is round.
        func row(_ k: Float) -> Float { 0.5 - 0.5 * cos(k * .pi) * (1 - 0.25 * (1 - pow(2 * k - 1, 2))) }

        func grid(_ rows: Int, _ columns: Int, part: Float, spread: Bool = false, _ point: (Float, Float) -> Color3) {
            let start = UInt16(m.vertices.count)
            for i in 0...rows {
                for j in 0...columns {
                    let k = Float(i) / Float(rows), a = Float(j) / Float(columns), d: Float = 0.004
                    func at(_ k: Float, _ a: Float) -> Color3 { point(spread ? row(k) : k, a) }
                    let along = at(min(1, k + d), a) - at(max(0, k - d), a)
                    let across = at(k, min(1, a + d)) - at(k, max(0, a - d))
                    var n = cross(across, along)
                    n = length(n) > 1e-9 ? normalize(n) : Color3(0, 0, k < 0.5 ? 1 : -1)
                    _ = m.add(at(k, a), n, part)
                }
            }
            let wide = UInt16(columns + 1)
            for i in 0..<UInt16(rows) {
                for j in 0..<UInt16(columns) {
                    let a = start + i * wide + j
                    m.quad(a, a + wide, a + wide + 1, a + 1)
                }
            }
        }
        // Upper: an arch from the inner to the outer edge of the sole.
        func arch(_ t: Float, _ a: Float) -> Color3 {
            let side = -cos(a * .pi), up = pow(max(0, sin(a * .pi)), 0.72)
            let w = (side < 0 ? lerp(inner, t) : lerp(outer, t)) * 0.93 * round(t, heel: 0.11, toe: 0.20)
            // Full at the sole, slimmer at the ankle.
            let slim = 1 - 0.24 * up * (t < 0.45 ? 1 : 0.35), width = side * pow(max(0.0001, abs(side)), -0.18)
            let top = (lerp(height, t) - base) * (0.45 + 0.55 * round(t, heel: 0.03, toe: 0.24))
            return Color3(max(-1, min(1, width)) * w * slim, base + up * top, z(t) + (t < 0.2 ? 0.018 * (1 - t / 0.2) * (1 - up) : 0))
        }
        let long: Float = 0.150, half: Float = 0.072, middle: Float = 0.232
        grid(64, 40, part: 1, spread: true) { t, a in
            var p = arch(t, a)
            // The opening sinks in.
            let e = pow((t - middle) / long, 2) + pow(p.x / half, 2)
            if e < 1, a > 0.1, a < 0.9 { p.y -= 0.10 * min(1, (1 - e) * 2.2) }
            return p
        }
        // Sole with a bulge, and a lip on top of it.
        let shape: [(Float, Float)] = [(0.90, 0), (1.02, 0.010), (1.08, 0.040), (1.07, 0.080), (1.00, 0.100), (0.84, 0.102)]
        for end in [Float(-1), 1] {
            grid(56, 15, part: 0, spread: true) { t, a in
                let k = a * Float(shape.count - 1), i = min(shape.count - 2, Int(k)), f = k - Float(i)
                let s = (shape[i].0 + (shape[i + 1].0 - shape[i].0) * f, shape[i].1 + (shape[i + 1].1 - shape[i].1) * f)
                let w = (end < 0 ? lerp(inner, t) : lerp(outer, t)) * round(t, heel: 0.12, toe: 0.20)
                // Toes and heel curve up a little.
                let lift = 0.040 * pow(max(0, (t - 0.74) / 0.26), 2) + 0.015 * pow(max(0, (0.08 - t) / 0.08), 2)
                return Color3(end * w * s.0, s.1 + lift, z((t - 0.5) * (1 + 0.05 * s.0) + 0.5))
            }
        }
        grid(40, 2, part: 0, spread: true) { t, a in
            let w = (a < 0.5 ? -lerp(inner, t) * (1 - 2 * a) : lerp(outer, t) * (2 * a - 1)) * round(t, heel: 0.12, toe: 0.20)
            return Color3(w * 0.9, 0.040 * pow(max(0, (t - 0.74) / 0.26), 2), z((t - 0.5) * 1.045 + 0.5))
        }
        /// The height of the upper at a place.
        func top(_ t: Float, _ x: Float) -> Float {
            let w = arch(t, x < 0 ? 0.001 : 0.999).x, r = min(1, abs(x / w)), side = pow(r, 1 / 0.82)
            return base + pow(max(0, 1 - side * side), 0.36) * (arch(t, 0.5).y - base)
        }
        // A soft collar around the opening.
        grid(48, 12, part: 2) { k, a in
            let angle = k * 2 * .pi, ring = a * 2 * .pi, c = cos(angle), s = sin(angle)
            let x = half * c, t = middle + long * s, out = Color3(c, 0, -s)
            return Color3(x, top(t, x) + 0.004, z(t)) + out * 0.017 * cos(ring) + Color3(0, 0.019, 0) * sin(ring)
        }
        // Tongue and laces lie on the upper.
        grid(12, 10, part: 2) { k, a in
            let t = 0.335 + 0.29 * k, p = arch(t, 0.5 + (a - 0.5) * 0.24)
            return p + Color3(0, 0.010 + 0.045 * pow(1 - k, 3), 0.025 * pow(1 - k, 3))
        }
        for i in 0..<5 {
            let t = 0.430 + 0.042 * Float(i)
            grid(16, 8, part: 4) { k, a in
                let s = (k - 0.5) * 2, ring = a * 2 * .pi, end = max(0, 1 - pow(s, 8))
                let p = arch(t + 0.012 * s * (i % 2 == 0 ? 1 : -1), 0.5 + 0.19 * s), up = normalize(Color3(p.x * 3, 0.35, 0))
                return p + up * (0.012 + 0.010 * sin(ring) * end) + Color3(0, 0, 0.011 * cos(ring) * end)
            }
        }
        return m
    }
}

// MARK: - Matrices

func perspective(_ fov: Float, _ aspect: Float, _ near: Float, _ far: Float) -> float4x4 {
    let y = 1 / tan(fov / 2), x = y / aspect, z = far / (near - far)
    return float4x4(SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1), SIMD4(0, 0, z * near, 0))
}
func lookAt(_ eye: Color3, _ target: Color3, roll: Float) -> float4x4 {
    let z = normalize(eye - target)
    var x = normalize(cross(Color3(0, 1, 0), z))
    var y = cross(z, x)
    let c = cos(roll), s = sin(roll)
    (x, y) = (x * c + y * s, y * c - x * s)
    return float4x4(
        SIMD4(x.x, y.x, z.x, 0), SIMD4(x.y, y.y, z.y, 0), SIMD4(x.z, y.z, z.z, 0),
        SIMD4(-dot(x, eye), -dot(y, eye), -dot(z, eye), 1))
}
