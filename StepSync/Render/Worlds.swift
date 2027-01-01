import Foundation
import simd

/// The places the road leads through. The order is the one the shaders use.
enum World: String, Codable, CaseIterable, Identifiable {
    case city, sunset, orbit, ice, sky, lava, desert, stage
    var id: String { rawValue }
    var index: Int { World.allCases.firstIndex(of: self)! }
    var title: String {
        switch self {
        case .city: "Neon City"
        case .sunset: "Sunset Coast"
        case .orbit: "Deep Orbit"
        case .ice: "Northern Lights"
        case .sky: "Sky Islands"
        case .lava: "Magma Core"
        case .desert: "Desert Night"
        case .stage: "Main Stage"
        }
    }

    struct Look {
        var top, middle, low, sun, fog: Color3
        var density: Float
        var light: Color3
        var ambient: Float
        var left, right, accent: Color3
    }
    var look: Look {
        switch self {
        case .city:
            Look(top: [0.010, 0.008, 0.045], middle: [0.045, 0.015, 0.15], low: [0.34, 0.05, 0.42], sun: [0.9, 0.5, 1.1], fog: [0.10, 0.03, 0.20], density: 0.0115,
                 light: [-0.3, 0.8, 0.5], ambient: 0.35, left: [0.04, 0.80, 1.55], right: [1.65, 0.10, 0.72], accent: [0.50, 0.20, 1.60])
        case .sunset:
            Look(top: [0.05, 0.02, 0.17], middle: [0.24, 0.03, 0.30], low: [0.95, 0.20, 0.20], sun: [1.60, 0.55, 0.38], fog: [0.34, 0.06, 0.24], density: 0.0105,
                 light: [0.0, 0.35, -0.9], ambient: 0.40, left: [0.05, 0.72, 1.55], right: [1.75, 0.34, 0.14], accent: [1.45, 0.14, 0.90])
        case .orbit:
            Look(top: [0.002, 0.002, 0.010], middle: [0.008, 0.008, 0.034], low: [0.03, 0.02, 0.09], sun: [1.35, 0.75, 0.42], fog: [0.010, 0.010, 0.040], density: 0.0085,
                 light: [-0.7, 0.5, 0.5], ambient: 0.55, left: [0.14, 0.52, 1.80], right: [1.70, 0.55, 0.08], accent: [0.70, 0.15, 1.40])
        case .ice:
            Look(top: [0.004, 0.015, 0.050], middle: [0.010, 0.065, 0.14], low: [0.06, 0.23, 0.35], sun: [0.60, 0.95, 1.30], fog: [0.04, 0.16, 0.26], density: 0.0105,
                 light: [0.4, 0.8, 0.3], ambient: 0.60, left: [0.06, 1.00, 1.30], right: [0.90, 0.22, 1.70], accent: [0.10, 1.25, 0.70])
        case .sky:
            Look(top: [0.07, 0.27, 0.80], middle: [0.26, 0.52, 0.95], low: [0.66, 0.60, 0.92], sun: [1.45, 1.20, 0.80], fog: [0.36, 0.50, 0.95], density: 0.0070,
                 light: [-0.4, 0.8, 0.4], ambient: 0.50, left: [0.03, 0.36, 1.45], right: [1.65, 0.13, 0.42], accent: [1.50, 0.85, 0.08])
        case .lava:
            Look(top: [0.020, 0.004, 0.006], middle: [0.10, 0.015, 0.010], low: [0.72, 0.13, 0.02], sun: [1.60, 0.50, 0.12], fog: [0.26, 0.045, 0.018], density: 0.0120,
                 light: [0.2, 0.5, -0.7], ambient: 0.40, left: [0.10, 0.62, 1.75], right: [1.80, 0.28, 0.04], accent: [1.80, 0.40, 0.05])
        case .desert:
            Look(top: [0.006, 0.008, 0.040], middle: [0.03, 0.03, 0.13], low: [0.30, 0.14, 0.20], sun: [1.20, 0.85, 0.50], fog: [0.14, 0.08, 0.13], density: 0.0095,
                 light: [0.5, 0.7, -0.3], ambient: 0.50, left: [0.04, 0.85, 1.05], right: [1.70, 0.58, 0.06], accent: [1.40, 0.60, 0.15])
        case .stage:
            Look(top: [0.004, 0.004, 0.012], middle: [0.015, 0.010, 0.040], low: [0.08, 0.03, 0.16], sun: [1.00, 1.00, 1.20], fog: [0.030, 0.015, 0.070], density: 0.0110,
                 light: [0.0, 0.9, 0.3], ambient: 0.50, left: [0.08, 0.50, 1.80], right: [1.75, 0.10, 0.50], accent: [0.60, 0.20, 1.60])
        }
    }
}

/// What stands beside a stretch of the road. Positions are relative to its near end.
struct Scenery {
    static let length: Float = 24
    var boxes: [Instance] = []
    var pyramids: [Instance] = []  // four sides
    var rocks: [Instance] = []  // six sides

    private var dice: Dice
    private mutating func random(_ a: Float, _ b: Float) -> Float { a + (b - a) * Float(dice.roll()) }
    private mutating func chance(_ p: Double) -> Bool { dice.roll() < p }

    init(_ world: World, _ number: Int) {
        dice = Dice("\(world.rawValue) \(number)")
        let look = world.look
        let gate = number % 3 == 0
        for side in [Float(-1), 1] {
            switch world {
            case .city: city(side, look, number)
            case .sunset: sunset(side, look)
            case .orbit: orbit(side, look)
            case .ice: ice(side, look)
            case .sky: islands(side, look)
            case .lava: lava(side, look)
            case .desert: desert(side, look, number)
            case .stage: stage(side, look, number)
            }
        }
        if gate { self.gate(world, look) }
    }

    private mutating func box(_ at: Color3, _ half: Color3, _ color: Color3, glow: Float = 0, corner: Float = 0.05, turn: Float = 0, roll: Float = 0, pitch: Float = 0, _ material: Instance.Material = .matte, seed: Float = 0) {
        boxes.append(Instance(at, half, color, glow: glow, corner: corner, turn: turn, roll: roll, pitch: pitch, material: material, seed: seed))
    }
    private mutating func ball(_ at: Color3, _ r: Color3, _ color: Color3, glow: Float = 0, _ material: Instance.Material = .matte) {
        box(at, r, color, glow: glow, corner: 99, material)
    }

    private mutating func city(_ side: Float, _ look: World.Look, _ number: Int) {
        for row in 0..<3 {
            var z: Float = 0
            while z < Self.length - 2 {
                let depth = random(2.4, 4.2), width = random(2.2, 4.0)
                let height = random(6, 15) + Float(row) * random(5, 13)
                let x = side * (7.2 + Float(row) * 9 + width + random(0, 2))
                let tone: Color3 = chance(0.5) ? [0.10, 0.12, 0.30] : [0.20, 0.07, 0.26]
                box([x, height - 1, -z - depth], [width, height, depth], tone, glow: chance(0.4) ? 1.6 : 0.3, corner: 0.08, .tower, seed: random(0, 1))
                if row == 0 && chance(0.55) {  // a sign on the wall
                    let c = chance(0.5) ? look.left : look.right
                    box([x - side * (width + 0.15), random(4, 9), -z - depth], [0.08, random(1, 2.4), random(0.7, 1.5)], c, glow: 1.3, corner: 0.06, .light)
                }
                if chance(0.3) { box([x, 2 * height + 0.5, -z - depth], [0.06, 1.8, 0.06], [1.6, 0.1, 0.1], glow: 1.5, corner: 0.05, .light) }
                z += 2 * depth + random(0.3, 1.6)
            }
        }
        for k in 0..<2 {  // street lamps
            let z = -Float(k) * 12 - 3
            box([side * 4.1, 1.8, z], [0.07, 2.2, 0.07], [0.12, 0.12, 0.2], corner: 0.05, .metal)
            box([side * 3.6, 3.95, z], [0.6, 0.06, 0.1], side < 0 ? look.left : look.right, glow: 2.2, corner: 0.05, .light)
        }
    }
    private mutating func palm(_ at: Color3, _ height: Float, _ leaf: Color3, _ trunk: Color3, _ glow: Float = 0) {
        let lean = random(-0.14, 0.14)
        for k in 0..<5 {
            let y = (Float(k) + 0.5) / 5 * height
            rocks.append(Instance(at + [lean * y * y * 0.35 / height * 3, y, 0], [0.24 - 0.02 * Float(k), height / 10 + 0.05, 0.24 - 0.02 * Float(k)], trunk, corner: 0.8, roll: -lean))
        }
        let head = at + [lean * height * 1.05, height, 0]
        for k in 0..<8 {
            let a = Float(k) / 8 * 2 * .pi + random(-0.2, 0.2)
            for (i, piece) in [(Float(0.9), Float(0.12)), (2.1, -0.35)].enumerated() {
                let (out, drop) = piece
                box(head + [cos(a) * out, drop + 0.15, -sin(a) * out], [0.72, 0.035, 0.24 - 0.07 * Float(i)], leaf, glow: glow, corner: 0.03, turn: a, roll: i == 0 ? 0.1 : -0.62)
            }
        }
    }
    private mutating func sunset(_ side: Float, _ look: World.Look) {
        for k in 0..<2 {
            palm([side * random(4.6, 6.2), -0.3, -Float(k) * 12 - random(0, 5)], random(4.6, 7.4), [0.05, 0.10, 0.14], [0.14, 0.05, 0.12])
        }
        for _ in 0..<2 {  // mountains with a bright edge
            let h = random(5, 13), w = random(6, 12)
            pyramids.append(Instance([side * random(28, 62), h - 1.5, -random(0, Self.length)], [w, h, w], [0.10, 0.03, 0.16], corner: 0, turn: random(0, 1.5)))
        }
        if chance(0.6) {
            let z = -random(4, 20)
            ball([side * random(9, 15), random(1.2, 2.4), z], Color3(repeating: random(0.9, 1.8)), [1, 0.9, 1], .metal)
        }
        box([side * 3.4, 0.05, -12], [0.05, 0.05, 11.2], look.accent, glow: 1.3, corner: 0.05, .light)
    }
    private mutating func orbit(_ side: Float, _ look: World.Look) {
        for _ in 0..<7 {
            let r = random(0.3, 2.6), x = side * random(7, 34)
            rocks.append(Instance([x, random(-9, 12), -random(0, Self.length)], [r, r * random(0.6, 1.1), r * random(0.7, 1.1)], [0.16, 0.14, 0.20], corner: random(0.35, 0.8), turn: random(0, 6), roll: random(0, 6), pitch: random(0, 6)))
        }
        for _ in 0..<2 {
            let c = chance(0.5) ? look.left : look.right, h = random(0.8, 2.2), p: Color3 = [side * random(6, 13), random(-3, 7), -random(0, Self.length)]
            rocks.append(Instance(p + [0, h, 0], [h * 0.42, h, h * 0.42], c, glow: 0.7, corner: 0.02, material: .crystal))
            rocks.append(Instance(p - [0, h * 0.6, 0], [h * 0.42, h * 0.6, h * 0.42], c, glow: 0.7, corner: 0.02, roll: .pi, material: .crystal))
        }
        box([side * 2.62, -0.35, -12], [0.09, 0.09, 12], side < 0 ? look.left : look.right, glow: 0.8, corner: 0.08, .light)
    }
    private mutating func ice(_ side: Float, _ look: World.Look) {
        for _ in 0..<5 {  // groups of crystals
            let at: Color3 = [side * random(4.6, 17), -0.4, -random(0, Self.length)], size = random(0.7, 1.9)
            for _ in 0..<3 {
                let h = size * random(0.8, 2.3)
                rocks.append(Instance(at + [random(-0.9, 0.9) * size, h * 0.85, random(-0.9, 0.9) * size], [0.34 * size, h, 0.34 * size], [0.25, 0.75, 1.05], glow: random(0, 0.6), corner: 0.12, turn: random(0, 2), roll: random(-0.4, 0.4), pitch: random(-0.3, 0.3), material: .crystal))
            }
        }
        for _ in 0..<5 {  // firs under snow
            let at: Color3 = [side * random(8, 30), -0.2, -random(0, Self.length)], s = random(0.8, 1.7)
            for k in 0..<3 {
                let w = (1.5 - 0.4 * Float(k)) * s
                rocks.append(Instance(at + [0, (1.1 + 1.05 * Float(k)) * s, 0], [w, 0.85 * s, w], k == 2 ? [0.72, 0.82, 0.95] : [0.10, 0.24, 0.30], corner: 0.05, turn: Float(k)))
            }
        }
        if chance(0.7) {
            let h = random(10, 22)
            pyramids.append(Instance([side * random(40, 70), h - 2, -random(0, Self.length)], [h * 0.95, h, h * 0.95], [0.30, 0.42, 0.60], corner: 0, turn: random(0, 1.5)))
        }
    }
    private mutating func islands(_ side: Float, _ look: World.Look) {
        for k in 0..<2 {
            let r = random(2.0, 4.6)
            let at: Color3 = [side * (4.6 + r + random(0, 9) * Float(k + 1)), random(-2.2, 1.4) + 2 * Float(k), -Float(k) * 12 - random(0, 8)]
            rocks.append(Instance(at - [0, r * 0.72, 0], [0.18 * r, r * 0.72, 0.18 * r], [0.52, 0.30, 0.26], corner: 5.2, turn: random(0, 1)))
            rocks.append(Instance(at + [0, 0.12, 0], [r, 0.22, r], [0.20, 0.72, 0.26], corner: 0.95, turn: random(0, 1)))
            for _ in 0..<3 {  // round trees
                let p = at + [random(-0.6, 0.6) * r, 0.3, random(-0.6, 0.6) * r], s = random(0.5, 1.0)
                box(p + [0, 0.5 * s, 0], [0.10 * s, 0.6 * s, 0.10 * s], [0.55, 0.32, 0.20], corner: 0.05)
                let c: [Color3] = [[1.0, 0.35, 0.60], [1.0, 0.72, 0.20], [0.28, 0.80, 0.42], [0.55, 0.42, 1.0]]
                ball(p + [0, 1.6 * s, 0], Color3(repeating: 0.72 * s), c[dice.pick(4)])
            }
        }
        for _ in 0..<2 {  // clouds
            let at: Color3 = [side * random(9, 34), random(-3, 9), -random(0, Self.length)], s = random(0.9, 2.2)
            for k in 0..<4 { ball(at + [(Float(k) - 1.5) * 1.15 * s, k % 3 == 0 ? 0 : 0.5 * s, 0], Color3(repeating: (k % 3 == 0 ? 0.8 : 1.15) * s), [1, 0.97, 1], glow: 0.12) }
        }
        if chance(0.55) {  // a balloon
            let at: Color3 = [side * random(7, 16), random(5, 11), -random(0, Self.length)], c = [look.left, look.right, look.accent][dice.pick(3)] * 0.62
            ball(at, [1.5, 1.75, 1.5], c)
            box(at - [0, 2.5, 0], [0.34, 0.26, 0.34], [0.5, 0.3, 0.16], corner: 0.08)
        }
    }
    private mutating func lava(_ side: Float, _ look: World.Look) {
        for _ in 0..<9 {  // basalt columns
            let h = random(0.6, 5.5)
            rocks.append(Instance([side * random(4.4, 17), h - 0.9, -random(0, Self.length)], [random(0.6, 1.1), h, random(0.6, 1.1)], [0.055, 0.040, 0.048], corner: random(0.85, 1), turn: random(0, 1)))
        }
        for _ in 0..<2 {
            let h = random(7, 19), x = side * random(30, 60), z = -random(0, Self.length)
            rocks.append(Instance([x, h - 2, z], [h * 0.9, h, h * 0.9], [0.05, 0.03, 0.035], corner: 0.16, turn: random(0, 1)))
            rocks.append(Instance([x, 2 * h - 2.2, z], [h * 0.15, h * 0.05, h * 0.15], [1.8, 0.5, 0.06], glow: 2.2, corner: 0.9, material: .light))
        }
        if chance(0.6) {  // a fall of lava
            let h = random(4, 8), x = side * random(12, 18), z = -random(3, 21)
            box([x, h - 1, z], [2.2, h, 1.2], [0.05, 0.03, 0.035], corner: 0.3)
            box([x - side * 1.95, h - 1, z], [0.4, h * 0.97, 0.7], [1.8, 0.42, 0.04], glow: 1.3, corner: 0.2, .light)
        }
    }
    private mutating func desert(_ side: Float, _ look: World.Look, _ number: Int) {
        if number % 2 == (side < 0 ? 0 : 1) {
            let h = random(7, 15)
            pyramids.append(Instance([side * (h + random(14, 30)), h - 1, -random(0, Self.length)], [h * 1.3, h, h * 1.3], [0.50, 0.32, 0.20], corner: 0, turn: .pi / 4 + random(-0.2, 0.2)))
        }
        palm([side * random(4.8, 7.5), -0.3, -random(0, 9)], random(4, 6.5), [0.06, 0.20, 0.13], [0.26, 0.15, 0.09])
        for k in 0..<2 {  // lanterns
            let z = -Float(k) * 12 - 6
            box([side * 3.3, 0.55, z], [0.05, 0.9, 0.05], [0.4, 0.25, 0.1], corner: 0.04, .metal)
            rocks.append(Instance([side * 3.3, 1.65, z], [0.20, 0.25, 0.20], look.accent, glow: 2.4, corner: 0.7, material: .light))
            pyramids.append(Instance([side * 3.3, 2.02, z], [0.28, 0.13, 0.28], [0.9, 0.6, 0.2], corner: 0.1, turn: .pi / 4, material: .metal))
        }
        if chance(0.5) {  // a dome between two towers
            let at: Color3 = [side * random(11, 19), 0, -random(6, 18)], stone: Color3 = [0.42, 0.28, 0.20]
            box(at + [0, 1.4, 0], [2.3, 2, 2.3], stone, corner: 0.1)
            ball(at + [0, 3.6, 0], [1.9, 1.9, 1.9], [1.0, 0.68, 0.25], .metal)
            box(at + [0, 6.0, 0], [0.05, 0.7, 0.05], [1, 0.7, 0.3], corner: 0.04, .metal)
            for x in [Float(-2.6), 2.6] {
                rocks.append(Instance(at + [x, 3, 1.6], [0.5, 3.6, 0.5], stone, corner: 0.75))
                ball(at + [x, 6.8, 1.6], [0.5, 0.6, 0.5], [1.0, 0.68, 0.25], .metal)
                box(at + [x, 5.6, 2.02], [0.14, 0.34, 0.06], look.accent, glow: 1.8, corner: 0.05, .light)
            }
        }
        for _ in 0..<2 {
            let r = random(0.3, 1.1)
            rocks.append(Instance([side * random(6, 20), r * 0.3 - 0.3, -random(0, Self.length)], [r, r * 0.8, r], [0.34, 0.20, 0.13], corner: 0.55, turn: random(0, 3)))
        }
    }
    private mutating func stage(_ side: Float, _ look: World.Look, _ number: Int) {
        for row in 0..<7 {  // the crowd
            var z = random(0, 0.8)
            while z < Self.length {
                let x = side * (4.1 + Float(row) * 1.35 + random(-0.3, 0.3)), tall = random(0.75, 1.0), seed = random(0, 9)
                box([x, tall - 0.55, -z], [0.34, tall, 0.26], [0.10, 0.10, 0.16], corner: 0.24, .crowd, seed: seed)
                box([x, 2 * tall - 0.28, -z], [0.21, 0.24, 0.21], [0.10, 0.10, 0.16], corner: 0.3, .crowd, seed: seed)
                if chance(0.45) {
                    for arm in [Float(-0.36), 0.36] { box([x + arm, 2 * tall - 0.05, -z], [0.07, 0.48, 0.07], [0.10, 0.10, 0.16], corner: 0.07, roll: -arm * 0.6, .crowd, seed: seed) }
                }
                z += random(1.15, 1.9)
            }
        }
        // Screens and speakers behind it.
        box([side * 19, 6.5, -12], [0.4, 5.2, 8], [0.12, 0.12, 0.2], glow: 0.6, corner: 0.1, .tower, seed: number % 2 == 0 ? 0.95 : 0.7)
        for k in 0..<4 {
            box([side * 16.6, 1 + 1.9 * Float(k), -1.6], [0.9, 0.86, 0.9], [0.05, 0.05, 0.07], corner: 0.12)
            ball([side * 16.6 - side * 0.72, 1 + 1.9 * Float(k), -1.6], [0.32, 0.6, 0.6], side < 0 ? look.left : look.right, glow: 0.8, .light)
        }
    }

    /// Something to run through now and then.
    private mutating func gate(_ world: World, _ look: World.Look) {
        switch world {
        case .city, .stage:
            for side in [Float(-1), 1] {
                let c = side < 0 ? look.left : look.right
                box([side * 3.35, 3.2, -1], [0.16, 4.2, 0.16], [0.1, 0.1, 0.16], corner: 0.1, .metal)
                box([side * 3.12, 3.2, -0.86], [0.05, 4.1, 0.05], c, glow: 2.0, corner: 0.05, .light)
                box([side * 1.62, 7.2, -0.86], [1.55, 0.05, 0.05], c, glow: 2.0, corner: 0.05, .light)
            }
            box([0, 7.42, -1], [3.5, 0.16, 0.16], [0.1, 0.1, 0.16], corner: 0.1, .metal)
        case .sunset:
            for k in 0..<3 {  // three triangles
                let z = -1.5 - Float(k) * 1.1, c = k == 1 ? look.left : look.accent
                box([-2.05, 3.0, z], [0.06, 4.1, 0.06], c, glow: 1.7, corner: 0.05, roll: -0.5, .light)
                box([2.05, 3.0, z], [0.06, 4.1, 0.06], c, glow: 1.7, corner: 0.05, roll: 0.5, .light)
            }
        case .orbit:
            for k in 0..<20 {  // a ring station
                let a = Float(k) / 20 * 2 * .pi
                box([cos(a) * 6.2, 1.5 + sin(a) * 6.2, -2], [0.92, 0.34, 0.8], [0.5, 0.52, 0.6], corner: 0.12, roll: -(a + .pi / 2), .metal)
                box([cos(a) * 5.8, 1.5 + sin(a) * 5.8, -2], [0.7, 0.05, 0.3], k % 2 == 0 ? look.left : look.right, glow: 1.6, corner: 0.04, roll: -(a + .pi / 2), .light)
            }
        case .ice:
            for side in [Float(-1), 1] {
                for k in 0..<4 {
                    let a = Float(k) * 0.36
                    rocks.append(Instance([side * (4.4 - 1.3 * sin(a) * Float(k) * 0.6), 0.6 + 1.75 * Float(k), -1], [0.62 - 0.08 * Float(k), 1.35, 0.62 - 0.08 * Float(k)], [0.30, 0.80, 1.10], glow: 0.5, corner: 0.7, roll: side * a, material: .crystal))
                }
            }
        case .sky:
            let colors: [Color3] = [[1.2, 0.15, 0.25], [1.3, 0.6, 0.05], [1.2, 1.0, 0.1], [0.15, 0.9, 0.35], [0.1, 0.5, 1.3], [0.6, 0.25, 1.2]]
            for (i, c) in colors.enumerated() {
                let r = 6.2 - 0.3 * Float(i)
                for k in 0...16 {
                    let a = Float(k) / 16 * .pi
                    box([cos(a) * r, sin(a) * r - 0.4, -1], [r * 0.105, 0.15, 0.3], c * 0.8, glow: 0.25, corner: 0.1, roll: -(a + .pi / 2))
                }
            }
        case .lava:
            for side in [Float(-1), 1] {
                for k in 0..<5 {
                    let a = Float(k) * 0.34
                    rocks.append(Instance([side * (4.7 - 0.42 * Float(k * k) * 0.55), 0.8 + 1.5 * Float(k), -1], [0.8 - 0.08 * Float(k), 1.15, 0.8 - 0.08 * Float(k)], [0.07, 0.045, 0.05], corner: 0.8, turn: Float(k), roll: side * a * 0.8))
                }
            }
            box([0, 7.5, -1], [2.2, 0.1, 0.1], look.accent, glow: 1.6, corner: 0.08, .light)
        case .desert:
            for side in [Float(-1), 1] { box([side * 3.7, 2.4, -1], [0.6, 3.2, 0.6], [0.46, 0.30, 0.20], corner: 0.1) }
            for k in 0...10 {
                let a = Float(k) / 10 * .pi
                box([cos(a) * 3.7, 5.5 + sin(a) * 2.2, -1], [0.62, 0.42, 0.6], [0.46, 0.30, 0.20], corner: 0.08, roll: -(a + .pi / 2) * 0.96)
                box([cos(a) * 3.2, 5.45 + sin(a) * 1.75, -0.5], [0.1, 0.1, 0.1], look.accent, glow: 2.2, corner: 0.1, .light)
            }
        }
    }
}
