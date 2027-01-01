import Foundation

/// One corner of a flat piece. Keep this in step with Shaders.metal.
struct Corner {
    var x, y, z: Float
    var u, v: Float
    var r, g, b, a: Float
    var kind, light, flash, fog: Float
}

func clamp(_ x: Float, _ low: Float = 0, _ high: Float = 1) -> Float { max(low, min(high, x)) }
func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}
/// The same number for the same house, every time.
func chance(_ a: Int, _ b: Int = 0) -> Float {
    var n = UInt32(truncatingIfNeeded: a + 7919 * b + 101) &* 0x2c1b_3c6d
    n = (n ^ (n >> 15)) &* 0x297a_2d39
    return Float(Double(n ^ (n >> 15)) / 4_294_967_296)
}

/// Builds the street as a list of flat pieces in space: houses, signs, arches,
/// tiles, the giant and the sneakers. `Painter` draws the list.
///
/// x points right, y up and z away from the player. The road is 2 wide and its
/// lanes have their middle at -0.5 and 0.5. Tiles are due at z = 1.
final class Street {
    static let tile: Float = 0.42  // half the width of a tile
    static let long: Float = 0.4  // its length
    static let far: Float = 4.6  // where tiles appear
    static let most = 3000  // pieces

    enum Kind: Float {
        case kit  // from the pictures of this place
        case plain, road, walk, curb, fire, dot, film, ring, rays
        case wear  // from the pictures of the shoes
    }
    /// Pieces of one group are drawn in the same way.
    enum Group: Int, CaseIterable { case sky, solid, ground, light, game, spark, front }

    /// How the player looks at it. All in pixels of the small picture, but for
    /// `high`, the height of the eye. `unit` is how many pixels one step to the
    /// side takes at z = 1.
    struct View {
        var width: Float = 1, height: Float = 1, horizon: Float = 0, unit: Float = 1, high: Float = 1
    }
    /// What the music does to the place.
    struct Scene {
        var place: Place
        var time = 0.0  // in seconds
        var scroll: Float = 0
        var pulse: Float = 0
        var hype: Float = 0
        var calm = false
    }

    private let corners = UnsafeMutableBufferPointer<Corner>.allocate(capacity: 4 * Street.most)
    private(set) var count = 0
    private(set) var ranges = [Range<Int>](repeating: 0..<0, count: Group.allCases.count)
    private var open: Group?
    private(set) var view = View()
    private var kit = Kit.all[0]
    /// Where the giant stands, for its fire.
    private(set) var body: (x: Float, top: Float, w: Float, h: Float, z: Float)?

    deinit { corners.deallocate() }
    var bytes: UnsafeRawBufferPointer { UnsafeRawBufferPointer(UnsafeMutableBufferPointer(rebasing: corners[0..<4 * count])) }

    func start(_ view: View, _ kit: Kit) {
        (self.view, self.kit, count, open, body) = (view, kit, 0, nil, nil)
        for i in ranges.indices { ranges[i] = 0..<0 }
    }
    func group(_ g: Group) {
        end()
        open = g
        ranges[g.rawValue] = count..<count
    }
    func end() { if let g = open { ranges[g.rawValue] = ranges[g.rawValue].lowerBound..<count } }

    // MARK: - Pieces

    typealias Point = SIMD3<Float>
    static let full = SIMD4<Float>(0, 0, 1, 1)
    static let round = SIMD4<Float>(-1, -1, 1, 1)

    /// Corners: top left, top right, bottom right, bottom left.
    func piece(_ kind: Kind, _ a: Point, _ b: Point, _ c: Point, _ d: Point, _ uv: SIMD4<Float>, _ tint: Color3 = Ink.white, _ alpha: Float = 1, light: Float = 0, flash: Float = 0, fog: Float = 1) {
        guard alpha > 0.004, count < Self.most else { return }
        let o = 4 * count
        count += 1
        func put(_ i: Int, _ p: Point, _ u: Float, _ v: Float) {
            corners[o + i] = Corner(x: p.x, y: p.y, z: p.z, u: u, v: v, r: tint.x, g: tint.y, b: tint.z, a: alpha, kind: kind.rawValue, light: light, flash: flash, fog: fog)
        }
        put(0, a, uv.x, uv.y)
        put(1, b, uv.z, uv.y)
        put(2, c, uv.z, uv.w)
        put(3, d, uv.x, uv.w)
    }
    /// Something flat that faces the player. x is its middle, y its foot.
    func stand(_ s: Kit.Spot, _ x: Float, _ y: Float, _ z: Float, _ wide: Float, flash: Float = 0, flip: Bool = false) {
        let high = wide * s.h / s.w, l = x - wide / 2, r = x + wide / 2
        piece(.kit, [l, y + high, z], [r, y + high, z], [r, y, z], [l, y, z], flip ? s.flipped : s.box, flash: flash)
    }
    /// Something flat on the road, between two distances.
    func lie(_ kind: Kind, _ uv: SIMD4<Float>, _ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ y: Float, _ tint: Color3 = Ink.white, _ alpha: Float = 1, light: Float = 0, flash: Float = 0, fog: Float = 0) {
        piece(kind, [x0, y, z1], [x1, y, z1], [x1, y, z0], [x0, y, z0], uv, tint, alpha, light: light, flash: flash, fog: fog)
    }
    /// A rectangle in pixels of the screen, as far away as z.
    func flat(_ kind: Kind, _ uv: SIMD4<Float>, _ x: Float, _ y: Float, _ w: Float, _ h: Float, _ z: Float, _ tint: Color3 = Ink.white, _ alpha: Float = 1, light: Float = 0, flash: Float = 0) {
        let k = z / view.unit, l = (x - view.width / 2) * k, r = (x + w - view.width / 2) * k
        let t = view.high - (y - view.horizon) * k, b = view.high - (y + h - view.horizon) * k
        piece(kind, [l, t, z], [r, t, z], [r, b, z], [l, b, z], uv, tint, alpha, light: light, flash: flash, fog: 0)
    }
    /// Something upright of one color, with its middle at x and y.
    private func block(_ x: Float, _ y: Float, _ z: Float, _ w: Float, _ h: Float, _ tint: Color3, _ alpha: Float, light: Float) {
        piece(.plain, [x - w, y + h, z], [x + w, y + h, z], [x + w, y - h, z], [x - w, y - h, z], Self.full, tint, alpha, light: light, fog: 0)
    }

    // MARK: - The place

    func sky(_ s: Scene) {
        let (width, height, horizon) = (view.width, view.height, view.horizon)
        let scale = max(1, (horizon + 2) / kit.sky.h), wide = kit.sky.w * scale, high = kit.sky.h * scale, top = horizon + 2 - high
        var x = (width - wide) / 2 - (width / wide / 2).rounded(.up) * wide, i = 0
        while x < width {
            if x + wide >= 0 {
                let uv = i % 2 == 1 ? kit.sky.flipped : kit.sky.box
                flat(.kit, uv, x, top, wide, high, 30)
                // Upside down below the horizon, for the wet road.
                flat(.kit, [uv.x, uv.w, uv.z, uv.y], x, horizon + 2, wide, high, 30)
            }
            x += wide
            i += 1
        }
        let r = min(width, height * 0.5) * 0.42, sway = s.calm ? 0 : Float(sin(s.time / 9)) * 3
        flat(.kit, kit.planet.box, (width * 0.8 - r / 2 + sway).rounded(), (horizon * 0.44 - r / 2).rounded(), r, r, 29)
    }

    func town(_ s: Scene) {
        let wall: Float = 1.5, slot: Float = 1.6, end: Float = 15
        let first = Int(((s.scroll + 0.2) / slot).rounded(.down)) - 1, last = Int(((s.scroll + end) / slot).rounded(.down))
        let sideTint = Color3(0.94, 0.94, 0.97), endTint = Color3(0.72, 0.7, 0.82)
        for i in stride(from: last, through: first, by: -1) {
            for n in [-1, 1] {
                let d = Float(n), a = chance(i, n + 5), b = chance(i, n + 15), c = chance(i, n + 25)
                let z0 = Float(i) * slot - s.scroll, z1 = z0 + slot - (c > 0.6 ? 0.34 : 0.05)
                if z1 < 0.25 { continue }
                let X = wall * d
                if a < (s.place.air == .petal || s.place.air == .snow ? 0.3 : 0.16) {
                    // A gap with something that grows there.
                    if let plant = s.place.plant { stand(kit.props[plant], d * 2.05, 0, z0 + 0.8, 1.35) }
                } else {
                    let k = Int(b * 5), high = 2.5 + c, near = d < 0 ? z0 : z1, far = d < 0 ? z1 : z0
                    piece(.kit, [X, high, near], [X, high, far], [X, 0, far], [X, 0, near], kit.sides[k].box, sideTint)
                    let l = d < 0 ? X - 1.25 : X, r = d < 0 ? X : X + 1.25
                    piece(.kit, [l, high, z0], [r, high, z0], [r, 0, z0], [l, 0, z0], kit.ends[k % 3].box, endTint)
                    // An awning above the shop window.
                    let y: Float = 36.0 / 112 * high, to = X - 0.26 * d, za = d < 0 ? z0 + 0.06 : z1 - 0.06, zb = d < 0 ? z1 - 0.06 : z0 + 0.06
                    piece(.kit, [X, y, za], [X, y, zb], [to, y - 0.17, zb], [to, y - 0.17, za], kit.roofs[k % 2].box)
                    // A sign that sticks out.
                    if a > 0.34 {
                        let sign = kit.signs[Int(chance(i, n + 35) * 5)], tall = 0.34 * sign.h / 16
                        stand(sign, X - 0.19 * d, min(high - tall - 0.05, 1.02 + 0.3 * c), z0 + 0.12 + 0.3 * b, 0.34, flash: 0.12 * s.pulse)
                    }
                }
                if a < 0.9 {
                    let p = Int(chance(i, n + 45) * 6), w = kit.props[p].w / (s.place.big[p] ? 88 : 74)
                    stand(kit.props[p], d * (1.14 + min(w, 0.56) / 2), 0, z0 + 0.45 + 0.7 * b, w, flash: 0.1 * s.pulse, flip: d > 0)
                }
            }
        }
    }

    func arches(_ s: Scene) {
        let gap: Float = 6.4, top: Float = 2.25, t: Float = 0.075, l: Float = 1.13
        var i = Int(((s.scroll + 15) / gap).rounded(.down))
        while true {
            let z = Float(i) * gap - s.scroll
            // Close to the player it dissolves, so that it never covers the street.
            let gone = min(1, max(0, (2.5 - z) / 0.9))
            if gone == 1 { break }
            let color = s.place.arches[((i % 3) + 3) % 3], x = l - t / 2, back = z + 0.14
            // What shows of its depth: the beam from below and the posts from inside.
            piece(.plain, [-x, top, back], [x, top, back], [x, top, z], [-x, top, z], Self.full, color * 0.3, light: 0.25, flash: -gone, fog: 0.6)
            for side in [-x, x] { piece(.plain, [side, top, back], [side, top, z], [side, 0, z], [side, 0, back], Self.full, color * 0.35, light: 0.25, flash: -gone, fog: 0.6) }
            for (zz, c, light, front) in [(z + 0.14, color * 0.45, Float(0.25), false), (z, color, 0.9 + 0.4 * s.pulse, true)] {
                func bar(_ x0: Float, _ x1: Float, _ y0: Float, _ y1: Float, _ c: Color3, _ light: Float) {
                    piece(.plain, [x0, y1, zz], [x1, y1, zz], [x1, y0, zz], [x0, y0, zz], Self.full, c, light: light, flash: -gone, fog: 0.6)
                }
                bar(-l - t, -l + t / 2, 0, top, c, light)
                bar(l - t / 2, l + t, 0, top, c, light)
                bar(-l - t, l + t, top, top + 0.15, c, light)
                if front {
                    bar(-l - 0.035, -l, 0, top, Ink.white, 1)
                    bar(l, l + 0.035, 0, top, Ink.white, 1)
                    bar(-l, l, top + 0.055, top + 0.09, Ink.white, 1)
                }
            }
            i -= 1
        }
    }

    func ground() {
        let end: Float = 15
        lie(.walk, Self.full, -4, -1.12, 0.3, end, 0, fog: 1)
        lie(.walk, Self.full, 1.12, 4, 0.3, end, 0, fog: 1)
        lie(.road, Self.full, -1.05, 1.05, 0.3, end, 0, fog: 1)
        lie(.curb, [0, 0, 0, 1], -1.13, -1.04, 0.3, end, 0.02, fog: 1)
        lie(.curb, [1, 0, 1, 1], 1.04, 1.13, 0.3, end, 0.02, fog: 1)
    }

    /// `pose` is one of 24 pictures of the giant: it dances, cheers or is furious.
    /// `near` says how far it has come in, `foot` where it stands.
    func giant(pose: Int, jump: Float, near: Float, from: Float, zoom: Float, flash: Float, at: Float = 0.5, foot: Float? = nil, tint: Color3 = Ink.white) {
        let z: Float = 4.7, w = 160 * zoom, h = 176 * zoom, y = foot ?? view.horizon + view.high * view.unit / z
        let x = view.width * at - w / 2 + (1 - near) * from * (view.width / 2 + w)
        let top = y - h + 3 * zoom - jump - (1 - near) * h * 0.35
        let u = kit.giant.x + 160 * Float(pose % 8), v = kit.giant.y + 176 * Float(pose >> 3)
        body = (x + w / 2, top, w, h, z)
        flat(.kit, [u, v, u + 160, v + 176], x.rounded(), top.rounded(), w, h, z, tint, flash: flash)
    }
    /// Rays and fire behind it.
    func power(_ s: Scene, burst: Float, rage: Float = 0) {
        let hype = max(s.hype, rage), hot: Color3 = rage > 0 ? [1, 0.12, 0.18] : s.place.hot
        guard let body, hype > 0.01 else { return }
        let t = Float(s.time.truncatingRemainder(dividingBy: 1000)), r = body.h * (1.25 + 0.5 * burst), fw = body.w * 1.34, fh = body.h * 1.5
        flat(.rays, Self.round, body.x - r, body.top + body.h * 0.45 - r, 2 * r, 2 * r, body.z + 0.4, hot, 0.42 * hype, light: 0.5, flash: t)
        flat(.fire, [-1, 0, 1, 1], body.x - fw / 2, body.top + body.h * 1.03 - fh, fw, fh, body.z + 0.1, hot, hype, light: 1, flash: t)
    }

    /// Snow, petals, embers: whatever floats around in this place.
    func air(_ s: Scene) {
        let kind = s.place.air
        if kind == .none { return }
        let t = Float(s.time.truncatingRemainder(dividingBy: 3600)), rise: Float = kind == .ember ? 0.55 : kind == .star ? 0.02 : kind == .dust ? 0.04 : -0.42
        func wrap(_ x: Float, _ n: Float) -> Float { x - n * (x / n).rounded(.down) }
        for i in 0..<(kind == .star ? 18 : 42) {
            let a = chance(i, 1), b = chance(i, 2), c = chance(i, 3)
            let z = 0.6 + wrap(c * 7 - s.scroll * 0.9, 7), y = wrap(b * 3 + rise * t * (0.6 + a), 3), x = (a - 0.5) * 4.4 + 0.12 * sin(t * 1.7 + 9 * b)
            let r: Float = kind == .petal ? 0.032 : 0.014 + 0.012 * c
            let color: Color3 =
                switch kind {
                case .petal: [1, 0.72, 0.86]
                case .dust: [1, 0.8, 0.55]
                case .star: [0.7, 0.95, 1]
                case .ember: [1, 0.55 + 0.3 * c, 0.15]
                case .confetti: s.place.arches[i % 3]
                default: Ink.white
                }
            let turn = kind == .petal || kind == .confetti ? abs(sin(t * 3 + 7 * a)) * 0.8 + 0.2 : 1
            block(x, y, z, r, r * turn, color, smooth(0.6, 1.1, z) * smooth(7.6, 6, z) * 0.9, light: kind == .ember || kind == .star ? 1 : kind == .confetti ? 0.6 : 0.1)
        }
    }

    // MARK: - The game

    private static func lane(_ foot: Foot) -> Float { foot == .left ? -0.5 : 0.5 }

    /// Where a foot has to land.
    func frame(_ foot: Foot, near: Float, fill: Float, flash: Float) {
        let x = Self.lane(foot), color = Ink.of(foot), z0 = 1 - Self.long / 2, z1 = 1 + Self.long / 2, w = Self.tile + 0.025, t = 0.032 + 0.02 * near
        lie(.plain, Self.full, x - w, x + w, z0, z1, 0.004, color, 0.16 + 0.24 * near + 0.5 * fill, light: 0.2 + 0.5 * fill, flash: 0.75 * flash)
        rim(x - w, x + w, z0, z1, t, color, 1, flash: flash)
    }
    /// A line of light around a part of the road, white in its middle.
    private func rim(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ t: Float, _ color: Color3, _ alpha: Float, flash: Float = 0) {
        for (o, s, c) in [(t, Float(0), color), (t * 0.28, t * 0.36, Ink.white)] {
            func line(_ a: Float, _ b: Float, _ za: Float, _ zb: Float) { lie(.plain, Self.full, a, b, max(0.3, za), max(0.3, zb), 0.006, c, alpha, light: 1, flash: flash) }
            line(x0 - t + s, x0 - t + s + o, z0 - t + s, z1 + t - s)
            line(x1 + t - s - o, x1 + t - s, z0 - t + s, z1 + t - s)
            line(x0 - t + s, x1 + t - s, z0 - t + s, z0 - t + s + o)
            line(x0 - t + s, x1 + t - s, z1 + t - s - o, z1 + t - s)
        }
    }
    /// `size` makes a smaller one.
    func tile(_ foot: Foot, _ z: Float, high: Float = 0.13, tint: Color3 = Ink.white, alpha: Float = 1, flash: Float = 0, size: Float = 1) {
        let i = foot.rawValue, x = Self.lane(foot), x0 = x - Self.tile * size, x1 = x + Self.tile * size, z0 = z - Self.long / 2 * size, z1 = z + Self.long / 2 * size
        // Shadow, side to the middle of the road, front and top.
        lie(.plain, Self.full, x0 - 0.02, x1 + 0.02, z0 - 0.03, z1 + 0.02, 0.003, [0.03, 0.01, 0.1], 0.5 * alpha)
        let xi = foot == .right ? x0 : x1, za = foot == .right ? z1 : z0, zb = foot == .right ? z0 : z1
        piece(.kit, [xi, high, za], [xi, high, zb], [xi, 0, zb], [xi, 0, za], kit.side[i].box, tint, alpha, flash: flash, fog: 0)
        piece(.kit, [x0, high, z0], [x1, high, z0], [x1, 0, z0], [x0, 0, z0], kit.front[i].box, tint, alpha, flash: flash, fog: 0)
        lie(.kit, kit.top[i].box, x0, x1, z0, z1, high, tint, alpha, flash: flash)
    }
    func strip(_ foot: Foot, _ z0: Float, _ z1: Float, tint: Color3 = Ink.white, alpha: Float = 1, flash: Float = 0) {
        let x = Self.lane(foot), w = Self.tile * 0.86
        lie(.kit, kit.hold[foot.rawValue].box, x - w, x + w, max(0.3, z0), z1, 0.03, tint, alpha, light: 0.25, flash: flash)
    }
    func join(_ z: Float, _ alpha: Float) {
        piece(.kit, [-0.1, 0.13, z], [0.1, 0.13, z], [0.1, 0.01, z], [-0.1, 0.01, z], kit.pair.box, Ink.white, alpha, light: 1, fog: 0)
    }
    /// Both lanes glow up to the far end of the road.
    func lanes(_ strength: Float, _ s: Scene) {
        for foot in Foot.allCases {
            let x = Self.lane(foot), w = Self.tile + 0.025
            for n in 0..<4 {
                let z = 1.2 + 0.85 * Float(n)
                lie(.plain, Self.full, x - w, x + w, z, z + 0.85, 0.003, Ink.of(foot), strength * (0.34 - 0.07 * Float(n)) * (0.75 + 0.5 * s.pulse), light: 0.7)
            }
        }
    }
    /// Ice across both lanes: nobody moves. Or a stretch of little tiles for
    /// many quick steps.
    func zone(_ kind: Zone.Kind, _ from: Float, _ to: Float, _ alpha: Float, _ s: Scene) {
        let a = max(0.42, from), b = min(Self.far, to), w: Float = 0.95
        guard b - a > 0.03 else { return }
        let color: Color3 = kind == .freeze ? [0.56, 0.9, 1] : [1, 0.82, 0.25]
        lie(.plain, Self.full, -w, w, a, b, 0.012, color, alpha * (kind == .freeze ? 0.5 : 0.2), light: kind == .freeze ? 0.3 : 0.15)
        // Everything on it moves along with the road.
        func marks(_ gap: Float, _ draw: (Int, Float) -> Void) {
            for i in stride(from: Int(((b + s.scroll) / gap).rounded(.up)), through: Int(((a + s.scroll) / gap).rounded(.down)), by: -1) {
                let z = Float(i) * gap - s.scroll
                if z > a + 0.08, z < b - 0.08 { draw(i, z) }
            }
        }
        if kind == .freeze {
            marks(0.16) { i, z in
                let c = chance(i, 61), x = (chance(i, 62) - 0.5) * 1.5, l = 0.1 + 0.24 * c
                lie(.plain, Self.full, x - l, x + l, z, z + 0.018 + 0.02 * c, 0.014, Ink.white, alpha * 0.75, light: 0.6)
                // Ice that grew at the edges.
                let side: Float = i % 2 == 0 ? -1 : 1, h = 0.1 + 0.2 * chance(i, 63), px = side * (w - 0.03)
                piece(.plain, [px, h, z], [px, h, z], [px + 0.06, 0, z], [px - 0.06, 0, z], Self.full, [0.8, 0.97, 1], alpha, light: 0.5, fog: 0)
            }
        } else {
            marks(0.3) { i, z in tile(i % 2 == 0 ? .left : .right, z, high: 0.06, alpha: alpha, flash: 0.25 * s.pulse, size: 0.52) }
        }
        rim(-w, w, a, b, 0.03, color, alpha)
    }

    struct Hit {
        var foot: Foot
        var born: Double
        var strength: Float
        var at: SIMD2<Float>?  // in the camera picture
        var seed: Int
    }
    /// Light, a ring and little squares where a foot came down well.
    func splash(_ hit: Hit, _ time: Double) {
        let age = Float(time - hit.born) / 0.62
        guard age >= 0, age <= 1 else { return }
        let x = Self.lane(hit.foot), color = Ink.of(hit.foot), k = hit.strength, fade = 1 - age, s = 0.34 + 0.3 * smooth(0, 0.8, age), d = s * 0.62
        lie(.ring, Self.round, x - s, x + s, 1 - d * 0.7, 1 + d * 1.3, 0.02, color, 0.8 * k * fade * fade, light: 1, flash: age)
        lie(.dot, Self.round, x - 0.7, x + 0.7, 0.62, 1.6, 0.02, color, 0.9 * k * fade * fade, light: 1)
        let up = 1.5 * smooth(0, 0.3, age)
        piece(.dot, [x - 0.44, up, 1], [x + 0.44, up, 1], [x + 0.44, -up, 1], [x - 0.44, -up, 1], Self.round, color, 0.7 * k * fade * fade, light: 1, fog: 0)
        let t = age * 0.62
        for i in 0..<Int((20 * k).rounded()) {
            let a = chance(hit.seed, i), b = chance(hit.seed, i + 50), c = chance(hit.seed, i + 90), y = 0.06 + (1.5 + 2.2 * b) * t - 5 * t * t
            if y < 0 { continue }
            let r = 0.018 + 0.026 * c
            block(x + (a - 0.5) * (0.7 + 2.6 * t), y, 1 + (c - 0.5) * 1.1 * (0.3 + t * 2), r, r, i % 3 != 0 ? color : Ink.white, fade > 0.25 ? 1 : 4 * fade, light: 1)
        }
    }

    // MARK: - On the screen

    /// The camera picture, cut off above `from` and below `to`.
    func film(_ place: SIMD4<Float>, from: Float, to: Float, strength: Float) {
        let a = max(place.y, from), b = min(place.y + place.w, to)
        guard b > a else { return }
        flat(.film, [0, (a - place.y) / place.w, 1, (b - place.y) / place.w], place.x, a, place.z, b - a, 0.5, Ink.white, strength)
    }
    func sneaker(_ index: Int, _ x: Float, _ y: Float, _ scale: Float, flip: Bool, flash: Float) {
        let u = 64 * Float(index)
        flat(.wear, flip ? [u + 64, 0, u, 96] : [u, 0, u + 64, 96], x - 32 * scale, y, 64 * scale, 96 * scale, 0.45, flash: flash)
    }
    /// A shoe from the side, large.
    func shown(_ index: Int, _ x: Float, _ y: Float, _ scale: Float, _ tint: Color3) {
        let u = 128 * Float(index % 6), v = 96 * Float(1 + index / 6)
        flat(.wear, [u, v, u + 128, v + 96], x - 64 * scale, y, 128 * scale, 96 * scale, 0.45, tint)
    }
    func shade(_ x: Float, _ y: Float, _ w: Float, _ h: Float, _ color: Color3, _ alpha: Float, light: Float = 0) {
        flat(.plain, Self.full, x, y, w, h, 0.5, color, alpha, light: light)
    }
}
