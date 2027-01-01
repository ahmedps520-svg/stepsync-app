import Foundation

/// The camera picture, as the scene sees it.
struct Film {
    var light: Float = 1
    /// How much each side moves.
    var glow: [Float] = [0, 0]
    /// Width by height.
    var ratio: Float = 0.5625
    var divider: Float = 0.5
    /// How far down the toes are.
    var focus: Float = 0.5
}

/// Everything that moves: the street, the giant, the tiles and the feet. It
/// knows nothing about Metal, `Painter` draws what it prepares. Measures are
/// points from the top left unless something else is said.
final class Show {
    enum Shot: Int, CaseIterable {
        case home, play, check, shoes, mine, results, plain
        /// Where the horizon is, how fast the street goes by, whether the giant
        /// is there, and how dark it is.
        var mix: SIMD4<Float> {
            switch self {
            case .home: [0.44, 0.9, 1, 0]
            case .play: [0.335, 0, 1, 0]
            case .check: [0.335, 0.25, 0, 0.35]
            case .shoes: [0.36, 0.5, 0, 0.12]
            case .mine: [0.42, 0.7, 1, 0]
            case .results: [0.36, 0.6, 1, 0]
            case .plain: [0.3, 0.4, 0, 0.5]
            }
        }
    }

    /// What the game tells it about a moment.
    struct Now {
        var time = 0.0  // of the song, in seconds
        var beat = 0.0
        var bass: Float = 0
        var mood = Mood.verse
        var travel = 2.1  // seconds a tile is on its way
        var tiles: ArraySlice<Round.Tile> = []
        var zones: [Zone] = []
        var fever = false
        var lift: [Float] = [0, 0]  // a raised foot or a finger that is off
        var moving = false  // a song is being played
        var energy: Float = 1
        var lost = false  // no energy is left
        var lively = false  // music plays behind a menu
        var film: Film?
    }

    /// Where things are during a song.
    struct Layout {
        var unit: Float  // from the middle of one lane to the other
        var horizon: Float
        var dock: Float  // the middle of a tile on its beat
        var lanes: [Float]  // the middle of each
        var half: Float  // half the width of a tile
        var high: Float { (dock - horizon) / unit }
        /// Where something on the road at a distance appears.
        func y(_ z: Float) -> Float { horizon + (dock - horizon) / z }
        var top: Float { y(1 + Street.long / 2) }
        var bottom: Float { y(1 - Street.long / 2) }

        init(width: Float, height: Float, inset: SIMD2<Float>) {
            let low = max(0, inset.x - 16)  // room for the camera at the top of a phone
            unit = min(width, 460, height * 0.6) * 0.405
            horizon = height * 0.335 + 0.4 * low
            dock = height * 0.655 + 0.25 * low
            lanes = [width / 2 - unit / 2, width / 2 + unit / 2]
            half = Street.tile * unit
        }
    }

    var world: World
    var sneaker: String
    /// Shoes the player does not have yet are only a shadow.
    var locked = false
    var shot: Shot
    var reduceMotion = false
    /// Very good: the giant keeps burning on the results.
    var triumph = false
    /// After a lost song: the giant is still angry on the results.
    var sore = false
    /// Above and below the part of the screen that is free.
    var inset = SIMD2<Float>(59, 34)
    /// Where the words at the bottom of some screens begin.
    var low: [Shot: Float] = [:]
    /// Gets the pictures of a place, and says whether they are there.
    var prepare: (World) -> Bool = { _ in true }

    // What to draw.
    let street = Street()
    private(set) var shownWorld: World
    /// The small picture: how many of its pixels fit, and how large they are.
    private(set) var grid = (scale: 1, width: 1, height: 1)
    private(set) var ride: Float = 0  // how far the street went by
    private(set) var pulse: Float = 0
    private(set) var light: Float = 1
    private(set) var glow: [Float] = [0, 0]
    private(set) var middle: Float = 0  // in pixels
    private(set) var fade: [Float] = [0, 1]
    private(set) var veil: Float = 1
    private(set) var dim: Float = 0
    /// How red everything is, because the energy is nearly gone.
    private(set) var rage: Float = 0
    /// What is left to see while the picture closes: a circle around the face, in
    /// pixels. Below 0 it is open.
    private(set) var hole: SIMD3<Float> = [0, 0, -1]

    private var width: Float = 390
    private var height: Float = 844
    private var k: Float = 1  // pixels in one point
    private var clock = 0.0
    private var shown = Dictionary(uniqueKeysWithValues: Shot.allCases.map { ($0, Float(0)) })
    private var hype: Float = 0
    private var burst: Float = 0
    private var near: Float = 0
    private var fever: Float = 0
    private var peaking = false
    private var danger: Float = 0  // 1 is the moment before the energy is gone
    private var angry = false
    private var shut: Float = 0  // 1 leaves only the face
    private var film: SIMD4<Float>?
    private var hits: [Street.Hit] = []
    private var last: [Street.Hit?] = [nil, nil]
    private var bits: [(born: Double, seed: Int)] = []
    private var serial = 0

    init(world: World = .city, sneaker: String = "first", shot: Shot = .home) {
        (self.world, shownWorld, self.sneaker, self.shot) = (world, world, sneaker, shot)
        shown[shot] = 1
    }

    // MARK: - Things that happen

    /// A foot came down without a tile. `at` is where, for the camera check.
    func step(_ foot: Foot, at place: SIMD2<Float>? = nil) { stamp(foot, place == nil ? 0.45 : 1, place) }
    func hit(_ foot: Foot, _ judgement: Judgement) { stamp(foot, Float(0.35 + 0.65 * judgement.worth), nil) }
    private func stamp(_ foot: Foot, _ strength: Float, _ at: SIMD2<Float>?) {
        serial += 1
        let hit = Street.Hit(foot: foot, born: clock, strength: strength, at: at, seed: serial)
        if at == nil { last[foot.rawValue] = hit }
        hits.append(hit)
        if hits.count > 12 { hits.removeFirst() }
    }
    /// The song opens up.
    func drop() { burst = 1 }
    /// Confetti, for something good.
    func scatter(_ count: Int) {
        guard !reduceMotion else { return }
        for i in 0..<count * 3 {
            serial += 1
            bits.append((clock + Double(i % 7) * 0.03, serial))
        }
        if bits.count > 150 { bits.removeFirst(bits.count - 150) }
    }
    /// A new song starts.
    func begin() {
        (hits, last, bits) = ([], [nil, nil], [])
        (near, hype, burst, fever, peaking) = (0, 0, 0, 0, false)
        (danger, angry) = (0, false)
    }
    /// Where a point on the screen is between the edges of the camera picture.
    func divider(at x: Float) -> Float? { film.map { clamp((x - $0.x) / $0.z) } }

    // MARK: - Every picture

    private func ease(_ s: Shot) -> Float { smooth(0, 1, shown[s]!) }

    /// Fades to the night and back when the song moves to another place.
    private func travel(_ dt: Float) {
        let ready = prepare(world)
        if shownWorld != world || !ready {
            veil = min(1.01, veil + dt / 0.17)
            if veil > 1, ready { shownWorld = world }
        } else { veil = max(0, veil - dt / 0.32) }
    }

    func advance(_ passed: Double, _ now: Now, width: Float, height: Float, density: Float) {
        let dt = Float(min(0.06, max(0, passed)))
        clock += Double(dt)
        (self.width, self.height) = (width, height)
        let scale = max(1, min(width * density / 270, height * density / 585).rounded())
        grid = (Int(scale), Int((width * density / scale).rounded(.up)), Int((height * density / scale).rounded(.up)))
        k = density / scale
        travel(dt)
        let place = Layout(width: width, height: height, inset: inset)

        var mix = SIMD4<Float>(), sum: Float = 0
        for s in Shot.allCases {
            shown[s] = clamp(shown[s]! + (s == shot ? dt : -dt) / 0.3)
            let w = ease(s)
            var m = s.mix
            if s == .play || s == .check { m.x = place.horizon / height }
            mix += w * m
            sum += w
        }
        mix /= max(sum, 0.001)
        let playing = ease(.play), checking = ease(.check)

        // The music moves everything.
        let whole = now.beat.rounded(.down), phase = Float(now.beat - whole), index = Int(whole)
        pulse = reduceMotion ? 0.3 : exp(-3.2 * phase)
        let peak = now.fever || (now.mood == .peak && (now.moving || now.lively)) || (shot == .results && triumph)
        if peak, hype < 0.1, !peaking { burst = 1 }
        peaking = peak
        hype += ((peak ? 1 : 0) - hype) * (1 - exp(-dt / 0.26))
        burst *= exp(-dt / 0.32)
        fever = clamp(fever + (now.fever ? dt : -dt) / 0.3)
        // The less energy is left, the angrier the giant.
        let risk = shot == .play ? smooth(0.5, 0.06, now.energy) : 0
        danger += (risk - danger) * (1 - exp(-dt / 0.22))
        angry = danger > (angry ? 0.25 : 0.42)
        let closing = shot == .play && now.lost
        shut = clamp(shut + (closing ? dt : -dt / 0.42))
        let pace = (Street.far - 1) / Float(now.travel)
        ride += dt * ((now.moving && playing > 0.5 ? pace : 0) + mix.y * (reduceMotion ? 0.45 : 1.5))
        if ride > 9600 { ride -= 9600 }  // every pattern of the road fits into that
        let bump = (0.008 + 0.014 * hype) * pulse * (reduceMotion ? 0 : 1) + 0.05 * burst

        let view = Street.View(width: Float(grid.width), height: Float(grid.height), horizon: (height * mix.x * k).rounded(), unit: place.unit * k * (1 + bump), high: place.high)
        street.start(view, Kit.all[shownWorld.index])
        let scene = Street.Scene(place: shownWorld.place, time: clock, scroll: ride, pulse: pulse, hype: hype, calm: reduceMotion)
        street.group(.sky)
        street.sky(scene)
        street.group(.solid)
        street.town(scene)
        street.arches(scene)
        let comes = mix.z > 0.5 && (shot != .play || now.mood != .intro || now.time > 4.5)
        near = clamp(near + (comes ? dt : -dt) / (shot == .play ? 1.1 : 0.5))
        if near > 0 {
            let t = 1 - pow(1 - near, 3), pose = dance(now, index, phase)
            // It fits between the far end of the road and the words at the top.
            let over = inset.x + (shot == .home ? 104 : shot == .play ? 112 : 24)
            let ground = view.horizon + view.high * view.unit / 4.7
            var zoom = max(0.5, min(1.5, (ground - over * k) / 176, view.width / 160))
            if abs(zoom - 1) < 0.09 { zoom = 1 }
            let closer = 0.24 * danger * zoom, shake = reduceMotion ? 0 : 0.008 * danger * danger * Float(sin(clock / 0.017)), calm = 1 - 0.3 * danger
            street.giant(
                pose: angry ? 16 + pose.picture % 8 : pose.picture, jump: pose.jump, near: t, from: shownWorld.index % 2 == 0 ? 1 : -1, zoom: zoom + closer, flash: max(0.7 * burst, (1 - t) * 0.3), at: 0.5 + shake, foot: ground + 176 * closer,
                tint: [1, calm, calm])
        }
        street.group(.ground)
        street.ground()
        street.group(.light)
        street.power(scene, burst: burst, rage: angry ? danger : 0)
        street.air(scene)

        // The game itself.
        street.group(.game)
        self.film = nil
        (middle, glow, fade) = (view.width / 2, [0, 0], [0, 1])
        if let f = now.film, playing + checking > 0 {
            let at = lay(f, place, playing)
            film = at
            (middle, light, glow) = ((at.x + f.divider * at.z) * k, f.light, f.glow)
            let top = place.top - 96 + (at.y - place.top + 96) * (1 - playing), soft = shot == .check ? 1 : 1 + 89 * playing
            fade = [(top - 1) * k, (top + soft - 1) * k]
            let bottom = at.y + at.w + (height - at.y - at.w) * playing
            if shot == .check {
                // A frame around it.
                for (o, c) in [(Float(7), Color3(0.05, 0.02, 0.13)), (4, Ink.white)] { street.shade((at.x - o) * k, (at.y - o) * k, (at.z + 2 * o) * k, (at.w + 2 * o) * k, c, checking) }
            }
            street.film(at * k, from: top * k, to: bottom * k, strength: max(playing, checking))
            if checking > 0 { check(at, checking) }
        }
        if playing > 0 { play(now, scene, playing, place) }
        street.group(.front)
        if playing > 0, now.film == nil { sneakers(now, playing, place) }
        if ease(.shoes) > 0 {
            let s = min(width * 0.84 / 128, height * 0.3 / 96), y = inset.x + height * 0.075 + Float(sin(clock / 0.62)) * 5
            street.shown(Shoes.index(sneaker), (width / 2 + (1 - ease(.shoes)) * width) * k, y * k, s * k, locked ? [0.16, 0.12, 0.3] : Ink.white)
        }
        confetti()
        street.end()
        dim = mix.w * (shot == .check ? 0 : 1)
        rage = danger * (0.72 + 0.28 * pulse)
        hole = [0, 0, -1]
        if shut > 0 {
            let all = (view.width * view.width + view.height * view.height).squareRoot(), open = pow(1 - shut, 2.4)
            let middle: SIMD2<Float> = street.body.map { [$0.x, $0.top + $0.h * 0.27] } ?? [view.width / 2, view.height * 0.3], small = street.body.map { $0.h * 0.3 } ?? view.width * 0.2
            hole = [middle.x, middle.y, small + (all - small) * open]
        }
    }

    /// The giant shows the next step. Without a song it just dances.
    private func dance(_ now: Now, _ index: Int, _ phase: Float) -> (picture: Int, jump: Float) {
        if reduceMotion { return (0, 0) }
        let free = (Int(phase * 4) % 4 + (abs(index) % 2) * 4 + (shot == .results && sore ? 16 : hype > 0.5 || (shot == .results && triumph) ? 8 : 0), Float(0))
        guard shot == .play, !now.lost, let next = now.tiles.first(where: { $0.note.time > now.time - 0.07 })?.note else { return free }
        let gap = Float(next.time - now.time)
        if gap > 0.42 { return free }
        if next.pair { return (8 + (gap < 0.03 ? 0 : 4), 46 * sin(.pi * clamp(1 - gap / 0.34))) }
        let step = gap > 0.3 ? 0 : gap > 0.21 ? 1 : gap > 0.09 ? 2 : gap > 0.02 ? 3 : 0
        return ((next.foot == .right && step > 0 ? step + 4 : step) + (hype > 0.5 ? 8 : 0), 0)
    }

    /// Where the camera picture is on the screen.
    private func lay(_ f: Film, _ place: Layout, _ playing: Float) -> SIMD4<Float> {
        let t = shot == .check ? 0 : playing, cover = max(width * 1.2, min(height * 0.62, 560)), top = inset.x + 66, low = low[.check] ?? height - 210
        let box = min(width - 48, (low - top - 26) * f.ratio, 460)
        // While playing, the line between the feet sits in the middle and the
        // toes where the tiles arrive.
        let x = clamp(width / 2 - f.divider * cover, width - cover, 0), y = clamp(place.dock + 14 - f.focus * cover / f.ratio, height - cover / f.ratio - 10, height - cover / f.ratio + 130)
        let still = SIMD4((width - box) / 2, top, box, box / f.ratio), wide = SIMD4(x, y, cover, cover / f.ratio)
        return still + (wide - still) * t
    }
    private func check(_ at: SIMD4<Float>, _ alpha: Float) {
        let y = (at.y + at.w / 2) * k, dark = Color3(0.05, 0.02, 0.13)
        // The line between the feet, with a grip to drag it.
        street.shade(middle - 1.5 * k, at.y * k, 3 * k, at.w * k, Ink.white, alpha * 0.9)
        street.shade(middle - 13 * k, y - 24 * k, 26 * k, 48 * k, dark, alpha)
        street.shade(middle - 9 * k, y - 20 * k, 18 * k, 40 * k, [1, 0.82, 0.25], alpha)
        for hit in hits {
            let age = Float(clock - hit.born) / 0.8
            guard let p = hit.at, age < 1 else { continue }
            let x = (at.x + p.x * at.z) * k, y = (at.y + p.y * at.w) * k, r = (26 + 46 * age) * k
            for (kind, a) in [(Street.Kind.ring, 1 - age), (.dot, 0.9 * (1 - age))] { street.flat(kind, Street.round, x - r, y - r, 2 * r, 2 * r, 0.5, Ink.of(hit.foot), alpha * a, light: 0.8, flash: age) }
        }
    }

    private func play(_ now: Now, _ scene: Street.Scene, _ alpha: Float, _ place: Layout) {
        let pace = (Street.far - 1) / Float(now.travel), travel = now.travel
        func seen(_ z: Float) -> Float { smooth(Street.far, Street.far - 0.45, z) * alpha }
        if fever > 0 { street.lanes(fever * alpha, scene) }
        for zone in now.zones {
            let gap = zone.from - now.time, end = zone.to - now.time
            if gap < travel, end > 0 { street.zone(zone.kind, gap < 0 ? 1 - Street.long / 2 : 1 + Float(gap) * pace, 1 + Float(end) * pace, seen(1 + Float(max(0, gap)) * pace), scene) }
        }

        var near: [Float] = [0, 0], held = [false, false], tiles: [Round.Tile] = []
        for tile in now.tiles {
            let gap = tile.note.time - now.time, i = tile.note.foot.rawValue, missed = tile.done && (tile.hit == nil || tile.hit == .miss)
            if gap > travel { break }
            if (tile.done && !missed) || tile.note.end - now.time < -0.42 { continue }
            if tile.active { held[i] = true } else if !tile.done, gap > -0.2 { near[i] = max(near[i], clamp(1 - Float(abs(gap)) / 0.38)) }
            tiles.append(tile)
        }
        for foot in Foot.allCases {
            let i = foot.rawValue, hit = last[i], flash = (hit?.strength ?? 0) * smooth(0.26, 0.03, hit.map { Float(clock - $0.born) } ?? 9)
            street.frame(foot, near: near[i], fill: held[i] ? 0.8 : 0, flash: max(flash, held[i] ? 0.25 + 0.2 * Float(sin(clock / 0.05)) : 0) * alpha)
        }
        for tile in tiles.reversed() {
            let n = tile.note, gap = Float(n.time - now.time), late = tile.done, shake = Float(sin(clock / 0.045))
            let z = tile.active ? 1 : 1 + gap * pace, tail = 1 + (gap + Float(n.length)) * pace
            let tint: Color3 = late ? [0.4, 0.36, 0.5] : Ink.white, strength = late ? 0.75 * smooth(0.45, 0.8, z) * alpha : seen(z)
            if n.isHold { street.strip(n.foot, z, min(tail, Street.far), tint: tint, alpha: strength, flash: tile.active ? 0.15 + 0.1 * shake : 0) }
            if z < 0.42 { continue }
            if n.pair, n.foot == .left, !late { street.join(z - Street.long / 2 + 0.01, strength) }
            street.tile(n.foot, z, high: tile.active ? 0.05 : 0.13, tint: tint, alpha: strength, flash: tile.active ? 0.22 + 0.1 * shake : 0)
        }
        street.group(.spark)
        for hit in hits where hit.at == nil { street.splash(hit, clock) }
    }

    private func sneakers(_ now: Now, _ alpha: Float, _ place: Layout) {
        let size = place.half * 1.18 * k / 64, step = (place.bottom - place.top) * 0.62 * k
        for foot in Foot.allCases {
            let i = foot.rawValue, fresh = last[i].map { smooth(0.23, 0.06, Float(clock - $0.born)) } ?? 0, up = max(now.moving || fresh > 0 ? clamp(1 - now.lift[i]) : 0, fresh)
            let y = (place.bottom + 4) * k - step * up + (1 - alpha) * 160 * k + Float(sin(clock / 0.42 + Double(i) * 2)) * 1.2
            street.sneaker(Shoes.index(sneaker), place.lanes[i] * k, y, size * (1 + 0.05 * up), flip: foot == .left, flash: 0.25 * fresh)
        }
    }
    private func confetti() {
        bits.removeAll { clock > $0.born + 1.9 }
        for bit in bits {
            let t = Float(clock - bit.born)
            guard t > 0 else { continue }
            let a = chance(bit.seed, 1), b = chance(bit.seed, 2), c = chance(bit.seed, 3), side: Float = a < 0.5 ? 0 : 1
            let x = side * width + (0.5 - side) * width * (0.3 + 1.7 * b) * (1 - exp(-2.4 * t)), y = height * 0.62 - height * (0.85 + 0.5 * c) * t + 0.62 * height * t * t
            let w = 4 + 5 * c, colors = [Ink.left, Ink.right, Color3(1, 0.82, 0.25), Ink.white]
            street.shade(x * k, y * k, w * k, w * k * (0.25 + 0.75 * abs(sin(t * 9 + 7 * a))), colors[bit.seed % 4], smooth(1.9, 1.5, t), light: 0.5)
        }
    }
}
