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
    /// Parts: 0 sole, 1 upper, 2 toe cap and heel, 3 stripes, 4 laces, 5 inside.
    static func sneaker() -> Mesh {
        var m = Mesh()
        func lerp(_ keys: [(Float, Float)], _ t: Float) -> Float {
            guard let k = keys.firstIndex(where: { $0.0 >= t }), k > 0 else { return t <= keys[0].0 ? keys[0].1 : keys.last!.1 }
            let (a, b) = (keys[k - 1], keys[k])
            var f = (t - a.0) / (b.0 - a.0)
            f = f * f * (3 - 2 * f)
            return a.1 + (b.1 - a.1) * f
        }
        // Half widths of the sole on the inner and the outer side, heel to toe.
        let inner: [(Float, Float)] = [(0, 0.03), (0.03, 0.095), (0.12, 0.135), (0.42, 0.115), (0.72, 0.165), (0.88, 0.145), (0.97, 0.07), (1, 0.015)]
        let outer: [(Float, Float)] = [(0, 0.03), (0.03, 0.095), (0.12, 0.14), (0.42, 0.155), (0.70, 0.205), (0.86, 0.165), (0.96, 0.075), (1, 0.015)]
        let height: [(Float, Float)] = [(0, 0.20), (0.04, 0.33), (0.10, 0.365), (0.26, 0.315), (0.40, 0.345), (0.62, 0.225), (0.80, 0.165), (0.93, 0.125), (1, 0.05)]
        let rows = 40, around = 22
        let base: Float = 0.085
        func z(_ t: Float) -> Float { 0.5 - t }

        func grid(_ rows: Int, _ columns: Int, part: (Float, Float) -> Float, _ point: (Float, Float) -> Color3) {
            let start = UInt16(m.vertices.count)
            for i in 0...rows {
                for j in 0...columns {
                    let t = Float(i) / Float(rows), a = Float(j) / Float(columns)
                    let d: Float = 0.004
                    let along = point(min(1, t + d), a) - point(max(0, t - d), a)
                    let across = point(t, min(1, a + d)) - point(t, max(0, a - d))
                    var n = cross(across, along)
                    n = length(n) > 1e-9 ? normalize(n) : Color3(0, 1, 0)
                    _ = m.add(point(t, a), n, part(t, a))
                }
            }
            let row = UInt16(columns + 1)
            for i in 0..<UInt16(rows) {
                for j in 0..<UInt16(columns) {
                    let a = start + i * row + j
                    m.quad(a, a + row, a + row + 1, a + 1)
                }
            }
        }
        // Upper: an arch from the inner to the outer edge of the sole.
        grid(rows, around, part: { t, a in
            let up = sin(a * .pi)
            if t > 0.80 && up < 0.86 || t < 0.075 { return 2 }
            if up < 0.80 {
                let s = t + up * 0.16
                if (0.40...0.445).contains(s) || (0.49...0.535).contains(s) || (0.58...0.625).contains(s) { return 3 }
            }
            return 1
        }) { t, a in
            let side = -cos(a * .pi), up = pow(sin(a * .pi), 0.72)
            let w = (side < 0 ? lerp(inner, t) : lerp(outer, t)) * 0.93
            // Full at the sole, slimmer at the ankle.
            let slim = 1 - 0.22 * up * (t < 0.45 ? 1 : 0.35)
            let width = side * (abs(side) < 1 ? pow(abs(side), -0.18) : 1)
            return Color3(max(-1, min(1, width)) * w * slim, base + up * (lerp(height, t) - base), z(t))
        }
        // Sole with a bulge, and a lip on top of it.
        let shape: [(Float, Float)] = [(0.90, 0), (1.03, 0.012), (1.08, 0.045), (1.05, 0.085), (0.96, 0.100), (0.84, 0.102)]
        for end in [Float(-1), 1] {
            grid(rows, shape.count - 1, part: { _, _ in 0 }) { t, a in
                let k = a * Float(shape.count - 1), i = min(shape.count - 2, Int(k)), f = k - Float(i)
                let s = (shape[i].0 + (shape[i + 1].0 - shape[i].0) * f, shape[i].1 + (shape[i + 1].1 - shape[i].1) * f)
                let w = end < 0 ? lerp(inner, t) : lerp(outer, t)
                // Toes and heel curve up a little.
                let lift = 0.035 * pow(max(0, (t - 0.78) / 0.22), 2) + 0.015 * pow(max(0, (0.08 - t) / 0.08), 2)
                let long = (t - 0.5) * (1 + 0.035 * s.0) + 0.5
                return Color3(end * w * s.0, s.1 + lift, z(long))
            }
        }
        // The bottom.
        grid(rows, 2, part: { _, _ in 0 }) { t, a in
            let w = a < 0.5 ? -lerp(inner, t) * (1 - 2 * a) : lerp(outer, t) * (2 * a - 1)
            return Color3(w * 0.9, 0.035 * pow(max(0, (t - 0.78) / 0.22), 2), z(t))
        }
        // A soft collar around the dark opening.
        let center = Color3(0.004, 0.338, z(0.235))
        func collar(_ a: Float) -> Color3 {
            let c = cos(a), s = sin(a)
            return center + Color3(0.088 * c, 0.022 * s * -1 + 0.012 * c * c, -0.150 * s)
        }
        grid(36, 10, part: { _, _ in 2 }) { t, a in
            let angle = t * 2 * .pi, ring = a * 2 * .pi
            let p = collar(angle), q = normalize(Color3(cos(angle), 0, -sin(angle)))
            return p + q * 0.026 * cos(ring) + Color3(0, 0.026, 0) * sin(ring)
        }
        grid(36, 1, part: { _, _ in 5 }) { t, a in
            let p = collar(t * 2 * .pi)
            return center + (p - center) * a + Color3(0, 0.012 - 0.05 * (1 - a), 0)
        }
        // Tongue and laces.
        grid(8, 8, part: { _, _ in 2 }) { t, a in
            let s = (a - 0.5) * 2, k = 0.37 + 0.26 * t
            return Color3(s * 0.062, lerp(height, k) + 0.020 * (1 - s * s) + 0.05 * pow(1 - t, 2), z(k))
        }
        for i in 0..<5 {
            let k = 0.425 + 0.045 * Float(i)
            grid(10, 8, part: { _, _ in 4 }) { t, a in
                let s = (t - 0.5) * 2, ring = a * 2 * .pi
                let y = lerp(height, k) * (1 - 0.13 * s * s) + 0.022 - 0.012 * s * s
                return Color3(s * 0.088, y + 0.011 * sin(ring), z(k) + 0.011 * cos(ring) + 0.012 * s * (i % 2 == 0 ? 1 : -1))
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
