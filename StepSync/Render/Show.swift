import Foundation

/// One printed shape. Keep this in step with Shaders.metal.
struct Shape {
    enum Kind: Float {
        case box  // filled
        case frame  // an outline, `extra` is its width
        case hold  // stripes above a solid foot of `extra` points
        case sole  // a footprint, `extra` 1 mirrors it
        case shoe  // a shoe from above in printed dots, `extra` 1 mirrors it
        case disc
        case hatch  // diagonal lines, `extra` is half their width
    }
    var box: SIMD4<Float>  // middle and half size
    var tint: SIMD4<Float>  // color and strength
    var more: SIMD4<Float>  // kind, radius, turn, extra
    var rest: SIMD4<Float>  // picture, top edge, where it fades in, where it ends
}

/// What the shader needs to know about the whole sheet.
struct Sheet {
    var size = SIMD4<Float>()  // width, height, pixels per point, line between the feet
    var paper = SIMD4<Float>()
    var ink = SIMD4<Float>()
    var left = SIMD4<Float>()
    var right = SIMD4<Float>()
    var floor = SIMD4<Float>()  // pattern, its strength, how far it moved, strength of the camera picture
    var film = SIMD4<Float>()  // contrast, color on the left, color on the right
    var fade = SIMD4<Float>()  // the camera picture comes in from x to y and goes from z to w
    var place = SIMD4<Float>()  // where the camera picture lies
}

/// The camera picture, as the scene sees it.
struct Film {
    var gain: Float = 3
    var glow: [Float] = [0, 0]
    /// Width by height.
    var ratio: Float = 0.5625
    var divider: Float = 0.5
    /// How far down the toes are.
    var focus: Float = 0.5
}

private func clamp(_ x: Float, _ low: Float = 0, _ high: Float = 1) -> Float { max(low, min(high, x)) }
private func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}

/// Everything that moves: the floor, the tiles, the feet and their prints. It
/// knows nothing about Metal, `Printer` draws what it prepares. All measures
/// are points from the top left.
final class Show {
    enum Shot: Int, CaseIterable { case home, play, check, shoes, mine, results, plain }

    /// What the game tells it about a moment.
    struct Now {
        var time = 0.0  // of the song, in seconds
        var beat = 0.0
        var bass: Float = 0
        var travel = 2.1  // seconds a tile is on its way
        var tiles: ArraySlice<Round.Tile> = []
        var zones: [Zone] = []
        var fever = false
        var lift: [Float] = [0, 0]  // a raised foot or a finger that is off
        var moving = false
        var film: Film?
    }

    /// Where things are during a song.
    struct Layout {
        var lanes: [Float]  // the middle of each
        var half: Float
        var thick: Float  // how long a tile is
        var dock: Float  // the middle of a tile on its beat
        var top: Float  // of the frames
        var tall: Float
        var start: Float  // tiles fade in below this line

        init(width: Float, height: Float, inset: SIMD2<Float>) {
            let w = (width - 46) / 2, k = clamp(height / 844, 0.6, 1.2)
            tall = clamp(height * 0.225, 128, 210)
            top = height - max(inset.y * 0.6, 0) - 88 * k - tall
            thick = 58 * clamp(k, 0.8, 1.1)
            lanes = [18 + w / 2, 28 + w * 1.5]
            half = w / 2
            dock = top + thick / 2
            start = inset.x + 70
        }
    }

    var world: World
    var sneaker: String
    /// Shoes the player does not have yet are printed pale.
    var locked = false
    var shot: Shot { didSet { if shot != oldValue { since = 0 } } }
    var reduceMotion = false
    /// Above and below the part of the screen that is free.
    var inset = SIMD2<Float>(59, 34)
    /// Where the words at the bottom of the home and the check screen begin.
    var low: [Shot: Float] = [:]

    // What to draw.
    private(set) var sheet = Sheet()
    private(set) var shapes: [Shape] = []
    /// Every second part covers what is below it instead of darkening it.
    private(set) var cuts = [0]

    private var width: Float = 390
    private var height: Float = 844
    private var shown = Dictionary(uniqueKeysWithValues: Shot.allCases.map { ($0, Float(0)) })
    private var since: Float = 0
    private var clock = 0.0
    private var scroll: Float = 0
    private var walk: Float = 0
    private var lastBeat = 0.0
    private var look: World.Look
    private var floor: World
    private var tone: Float = 1
    private var thump: Float = 0
    private var fever: Float = 0
    private var place: SIMD4<Float>?
    /// This round is played with the camera, so there are no drawn shoes.
    private var filmed = false
    private var dice = Dice("prints")

    private struct Print {
        var foot: Foot
        var born: Double
        var scroll: Float
        var strength: Float
        var at: SIMD2<Float>?  // in the camera picture
    }
    private struct Stamp {
        var at: SIMD2<Float>
        var size, turn: Float
        var foot: Foot
        var born: Double
    }
    private var prints: [Print] = []
    private var stamps: [Stamp] = []
    private var hits: [(born: Double, strength: Float)?] = [nil, nil]

    init(world: World = .city, sneaker: String = "first", shot: Shot = .home) {
        self.world = world
        self.sneaker = sneaker
        self.shot = shot
        look = world.look
        floor = world
        shown[shot] = 1
    }

    // MARK: - Things that happen

    /// A foot came down without a tile. `at` is where, for the camera check.
    func step(_ foot: Foot, at place: SIMD2<Float>? = nil) { leave(foot, 0.35, place) }
    func hit(_ foot: Foot, _ judgement: Judgement) {
        let strength = Float(0.35 + 0.6 * judgement.worth)
        hits[foot.rawValue] = (clock, strength)
        leave(foot, strength, nil)
    }
    private func leave(_ foot: Foot, _ strength: Float, _ at: SIMD2<Float>?) {
        prints.append(Print(foot: foot, born: clock, scroll: scroll, strength: strength, at: at))
        if prints.count > 24 { prints.removeFirst() }
    }
    /// The song opens up: the floor is printed darker for a moment.
    func drop() { thump = 1 }
    /// Small prints all over the sheet, for something good.
    func scatter(_ count: Int) {
        guard !reduceMotion else { return }
        func random(_ a: Float, _ b: Float) -> Float { a + (b - a) * Float(dice.roll()) }
        for i in 0..<count {
            let foot: Foot = i % 2 == 0 ? .left : .right
            stamps.append(Stamp(at: [random(0.06, 0.94) * width, random(0.14, 0.66) * height], size: random(15, 30), turn: random(-0.9, 0.9), foot: foot, born: clock + Double(i) * 0.055))
        }
        if stamps.count > 60 { stamps.removeFirst(stamps.count - 60) }
    }
    /// A new song starts.
    func begin() {
        prints = []
        stamps = []
        hits = [nil, nil]
        scroll = 0
        fever = 0
        thump = 0
        filmed = false
    }

    /// Where a point on the screen is between the edges of the camera picture.
    func divider(at x: Float) -> Float? { place.map { clamp((x - $0.x) / $0.z) } }

    // MARK: - Every picture

    private func ease(_ s: Shot) -> Float { smooth(0, 1, shown[s]!) }

    func advance(_ passed: Double, _ now: Now, width: Float, height: Float, density: Float) {
        let dt = Float(min(0.06, max(0, passed)))
        clock += Double(dt)
        since += dt
        (self.width, self.height) = (width, height)
        shapes.removeAll(keepingCapacity: true)
        cuts = [0]
        for s in Shot.allCases { shown[s] = clamp(shown[s]! + (s == shot ? dt : -dt) / 0.26) }
        dye(dt)
        thump *= exp(-dt * 2.2)
        fever = clamp(fever + (now.fever ? dt : -dt) / 0.3)

        let place = Layout(width: width, height: height, inset: inset)
        let playing = ease(.play), checking = ease(.check)
        var middle = width / 2
        sheet = Sheet()
        if let film = now.film, playing + checking > 0 {
            let p = lay(film, place, playing)
            self.place = p
            filmed = true
            middle = p.x + film.divider * p.z
            let low = self.low[.check] ?? height - 250
            sheet.place = p
            sheet.film = [film.gain, film.glow[0], film.glow[1], 0]
            sheet.fade = [
                place.start + 10 * playing, place.start + 30 + 120 * playing,
                low - 34 + (height + 40 - low) * playing, low + 2 + (height + 40 - low) * playing,
            ]
        } else { self.place = nil }

        if ease(.home) > 0 { home(now, dt, ease(.home)) }
        if checking > 0, self.place != nil { check(checking, middle, place) }
        if playing > 0 { play(now, dt, playing, place) }
        if ease(.shoes) > 0 { shoes(ease(.shoes)) }
        if ease(.mine) > 0 { mine(ease(.mine)) }
        if ease(.results) > 0 { results(ease(.results)) }
        scattered()

        func four(_ c: Color3) -> SIMD4<Float> { [c.x, c.y, c.z, 1] }
        let beat = Float(now.beat - now.beat.rounded(.down))
        let pulse = reduceMotion ? 0 : now.bass * exp(-beat * 4)
        sheet.size = [width, height, density, middle]
        sheet.paper = four(look.paper)
        sheet.ink = four(World.Look.ink)
        sheet.left = four(look.left)
        sheet.right = four(look.right)
        let strength = 0.11 * tone * max(playing * (self.place == nil ? 1 : 0.35), ease(.home) * 0.7)
        sheet.floor = [Float(floor.index), strength * (1 + 0.45 * pulse + 1.3 * thump), scroll + walk, self.place == nil ? 0 : max(playing, checking)]
    }

    /// The colors glide from one floor to the next.
    private func dye(_ dt: Float) {
        let goal = world.look, t = 1 - exp(-dt / 0.16)
        look.paper += (goal.paper - look.paper) * t
        look.left += (goal.left - look.left) * t
        look.right += (goal.right - look.right) * t
        if floor != world {
            tone -= dt / 0.16
            if tone <= 0 { (floor, tone) = (world, 0) }
        } else { tone = min(1, tone + dt / 0.26) }
    }

    private func cover() { cuts.append(shapes.count) }
    private func add(
        _ kind: Shape.Kind, _ x: Float, _ y: Float, _ w: Float, _ h: Float, _ color: Color3, _ alpha: Float,
        radius: Float = 0, turn: Float = 0, extra: Float = 0, picture: Int = 0, top: Float = -1, enter: Float = 0, low: Float = 0
    ) {
        guard alpha > 0.004, w > 0, h > 0, y + h > 0, y - h < height else { return }
        shapes.append(Shape(box: [x, y, w, h], tint: [color.x, color.y, color.z, min(1, alpha)], more: [kind.rawValue, radius, turn, extra], rest: [Float(picture), top, enter, low]))
    }
    private func sole(_ foot: Foot, _ x: Float, _ y: Float, _ size: Float, _ alpha: Float, turn: Float = 0, top: Float = -1, low: Float = 0) {
        add(.sole, x, y, size, size * 2.6, look.color(foot), alpha, turn: turn, extra: Float(foot.rawValue), picture: Shoes.index(sneaker), top: top, low: low)
    }

    /// A walk down the page, one step in every bar.
    private func home(_ now: Now, _ dt: Float, _ alpha: Float) {
        let low = self.low[.home] ?? height - 330
        let unit = clamp(min(width / 390, (low - inset.x - 20) / 400), 0.5, 1.5), gait = 178 * unit
        // Stays on the beat, also when another song begins.
        let passed = Float(now.beat - lastBeat)
        lastBeat = now.beat
        if !reduceMotion {
            var off = Float((now.beat / 4).truncatingRemainder(dividingBy: 1)) - (walk / gait - (walk / gait).rounded(.down))
            off -= off.rounded()
            walk += max(0, (passed > 0 && passed < 1 ? passed / 4 : 0) + off * dt * 1.5) * gait
        }
        let newest = Int((walk / gait).rounded(.down)), first = inset.x + 190 * unit
        for n in stride(from: newest, to: newest - 5, by: -1) {
            let foot: Foot = n % 2 == 0 ? .left : .right
            let gone = walk - Float(n) * gait
            let landed = reduceMotion ? 1 : smooth(0, 9 * unit, gone)
            sole(foot, width / 2 + (foot == .left ? -75 : 75) * unit, first + gone, 56 * unit * (1.1 - 0.1 * landed), alpha * landed * (0.97 - 0.07 * gone / gait), turn: (foot == .left ? -9 : 8) * 0.01745, low: low)
        }
    }

    /// Puts the camera picture on the screen.
    private func lay(_ film: Film, _ place: Layout, _ playing: Float) -> SIMD4<Float> {
        let wide = max(width * 1.2, min(height * 0.62, 560)), tall = wide / film.ratio
        // For the check it sits between the buttons and the words below.
        let low = self.low[.check] ?? height - 250
        let still = SIMD2((width - wide) / 2, min(inset.x + 10, (low + 30 - tall) / 2 + 20))
        // While playing, the line between the feet sits in the middle and the
        // toes where the tiles arrive.
        let x = clamp(width / 2 - film.divider * wide, width - wide, 0)
        let y = clamp(place.dock + 26 - film.focus * tall, height - tall - 20, height - tall + 130)
        let at = still + (SIMD2(x, y) - still) * playing
        return [at.x, at.y, wide, tall]
    }

    private func check(_ alpha: Float, _ middle: Float, _ place: Layout) {
        guard let p = self.place else { return }
        let low = self.low[.check] ?? height - 250, ink = World.Look.ink
        let from = max(p.y, place.start + 16), to = min(p.y + p.w, low - 22)
        guard to > from else { return }
        // The line between the feet, with a grip to drag it.
        add(.box, middle, (from + to) / 2, 1.5, (to - from) / 2, ink, alpha)
        add(.box, middle, (from + to) / 2, 9, 22, ink, alpha, radius: 5)
        for print in prints {
            guard let at = print.at else { continue }
            let age = Float(clock - print.born) / 0.9
            if age > 1 { continue }
            sole(print.foot, p.x + at.x * p.z, p.y + at.y * p.w, 30 * (1 + 0.25 * smooth(0.12, 0, age)), alpha * smooth(1, 0.5, age), turn: print.foot == .left ? -0.1 : 0.1)
        }
    }

    private func play(_ now: Now, _ dt: Float, _ alpha: Float, _ place: Layout) {
        let (half, thick, dock, lanes, start) = (place.half, place.thick, place.dock, place.lanes, place.start)
        let travel = Float(now.travel), speed = (dock + thick) / travel  // points per second
        if now.moving { scroll += speed * dt }
        func seen(_ y: Float) -> Float { alpha * smooth(start, start + 70, y) }
        let camera = filmed, bottom = place.top + place.tall, ink = World.Look.ink

        // In Fever both lanes are dyed.
        if fever > 0 {
            for foot in Foot.allCases {
                add(.box, lanes[foot.rawValue], (start + bottom) / 2, half, (bottom - start) / 2, look.color(foot), alpha * 0.17 * smooth(0, 1, fever), radius: 6, enter: start)
                add(.hatch, lanes[foot.rawValue], (start + bottom) / 2, half, (bottom - start) / 2, look.color(foot), alpha * 0.20 * smooth(0, 1, fever), radius: 6, extra: 1.2, enter: start)
            }
        }

        // Stretches across both lanes.
        for zone in now.zones {
            let gap = Float(zone.from - now.time), end = Float(zone.to - now.time)
            guard gap < travel, end > 0 else { continue }
            let high = dock - end * speed - thick / 2, low = min(dock - gap * speed + thick / 2, bottom)
            let x = (lanes[0] + lanes[1]) / 2, w = (lanes[1] - lanes[0]) / 2 + half, y = (high + low) / 2, h = (low - high) / 2
            guard h > 2 else { continue }
            let strength = seen(low)
            add(.frame, x, y, w, h, ink, strength, radius: 6, extra: 3, enter: start)
            if zone.kind == .freeze {
                add(.hatch, x, y, w, h, ink, strength * 0.55, radius: 6, extra: 1.6, enter: start)
            } else {
                // Many small steps.
                var at = dock - (Float((zone.from * 4).rounded(.up)) / 4 - Float(now.time)) * speed, n = 0
                while at > high + 30 {
                    if at < low - 30 {
                        let foot: Foot = n % 2 == 0 ? .left : .right
                        sole(foot, lanes[foot.rawValue], at, 17, seen(at) * 0.9, turn: foot == .left ? -0.12 : 0.12)
                    }
                    at -= 46
                    n += 1
                }
            }
        }

        // Prints that were left on the floor. They show up from under the
        // shoe, or below the frame with a camera.
        let size = min(half * 0.62, place.tall * 0.27), foot = place.top + place.tall * 0.56, shoe = min(half * 1.32, place.tall * 0.6)
        let under = camera ? bottom + 2 : foot + shoe - 8
        for p in prints where p.at == nil {
            let fresh = smooth(0.14, 0, Float(clock - p.born))
            // Real feet matter more than the prints.
            sole(p.foot, lanes[p.foot.rawValue], foot + scroll - p.scroll, size * (1 + 0.06 * fresh), alpha * p.strength * (camera ? 0.4 : 1), turn: p.foot == .left ? -0.07 : 0.07, top: under)
        }

        var near: [Float] = [0, 0], held = [false, false]
        for tile in now.tiles {
            let n = tile.note, gap = Float(n.time - now.time), end = gap + Float(n.length)
            if gap > travel { break }
            let missed = tile.done && (tile.hit == nil || tile.hit == .miss)
            if tile.done || end < -0.26 {
                // A tile that was missed walks on as an empty shape.
                if !missed || end < -0.9 { continue }
            }
            let i = n.foot.rawValue, color = look.color(n.foot), x = lanes[i]
            var low = dock - gap * speed + thick / 2
            if tile.active {
                low = dock + thick / 2
                held[i] = true
            } else if !tile.done, gap > -0.2 { near[i] = max(near[i], 1 - gap / 0.42) }
            let high = low - thick - (tile.active ? max(0, end) : Float(n.length)) * speed
            let y = (high + low) / 2, h = (low - high) / 2
            let strength = seen(low) * (missed ? smooth(-0.9, -0.1, end) : 1)
            if missed {
                add(.frame, x, y, half, h, color, strength * 0.7, radius: 6, extra: 2)
            } else {
                // Long tiles reach in from above, so their top fades on its own.
                add(n.isHold ? .hold : .box, x, y, half, h, color, strength * (gap < 0 && !tile.active ? smooth(-0.17, -0.02, gap) : 1), radius: 6, extra: thick, enter: n.isHold ? start : 0)
            }
            // Both feet at once: one bar joins the two tiles.
            if n.pair, n.foot == .left, !missed, !tile.active {
                add(.box, (lanes[0] + lanes[1]) / 2, low - thick / 2, (lanes[1] - lanes[0]) / 2 - half + 14, 5, ink, strength, radius: 5)
            }
        }

        for f in Foot.allCases {
            let i = f.rawValue, y = place.top + place.tall / 2, color = look.color(f)
            var flash: Float = held[i] ? 0.55 : 0
            if let hit = hits[i], !held[i] { flash = smooth(0.36, 0.04, Float(clock - hit.born)) * hit.strength }
            add(.box, lanes[i], y, half, place.tall / 2, color, alpha * flash, radius: 6)
            add(.frame, lanes[i], y, half, place.tall / 2, color, alpha, radius: 6, extra: 3.5 + 3.5 * clamp(near[i]))
        }
        if camera { return }
        // The shoes, on a piece of blank paper so that they stay crisp.
        func stand(_ blank: Bool) {
            for f in Foot.allCases {
                let i = f.rawValue, lift = clamp(now.lift[i]), big = 1 + 0.05 * lift
                add(.shoe, lanes[i], foot - 7 * lift, shoe / 2 * big, shoe * big, blank ? look.paper : look.color(f), alpha, extra: Float(i), picture: Shoes.index(sneaker))
            }
        }
        cover()
        stand(true)
        cover()
        stand(false)
    }

    /// The shoe from above beside what it prints.
    private func shoes(_ alpha: Float) {
        let unit = clamp(min(width / 390, (height - 360) / 420), 0.45, 1.3), y = inset.x + 70 + 168 * unit
        let fresh = smooth(0.3, 0, since)
        add(.shoe, width / 2 - 84 * unit, y - 14 * fresh, 84 * unit, 168 * unit, look.left, alpha * (locked ? 0.45 : 1), turn: -0.05, picture: Shoes.index(sneaker))
        sole(.right, width / 2 + 88 * unit, y, 60 * unit, alpha * (locked ? 0.3 : 1), turn: 0.05)
    }
    /// Two steps that are still missing.
    private func mine(_ alpha: Float) {
        let unit = clamp(min(width / 390, height / 844), 0.6, 1.3)
        sole(.left, width / 2 - 70 * unit, height * 0.53, 54 * unit, alpha * 0.3, turn: -0.14)
        sole(.right, width / 2 + 70 * unit, height * 0.47, 54 * unit, alpha * 0.3, turn: 0.12)
    }
    private func results(_ alpha: Float) {
        let unit = clamp(min(width / 390, height / 844), 0.6, 1.4), land = smooth(0.1, 0.24, since)
        sole(.right, width - 92 * unit, inset.x + 176 * unit, 58 * unit * (1.12 - 0.12 * land), alpha * land, turn: 0.175)
    }
    private func scattered() {
        stamps.removeAll { clock > $0.born + 1.7 }
        for s in stamps {
            let age = Float(clock - s.born)
            guard age > 0 else { continue }
            sole(s.foot, s.at.x, s.at.y, s.size * (1 + 0.3 * smooth(0.12, 0, age)), 0.85 * smooth(0, 0.05, age) * smooth(1.7, 1.0, age), turn: s.turn)
        }
    }
}
