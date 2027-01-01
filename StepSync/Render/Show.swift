import Foundation
import simd

/// Colors of a pair of sneakers. The last number of each is how much it glows.
struct Skin: Equatable {
    var sole, upper, cap, stripes, laces, inside: SIMD4<Float>
}

/// Everything that moves in the picture: the road, the shoes, tiles and sparks.
/// It knows nothing about Metal, `Renderer` draws what it prepares.
final class Show {
    enum Shot { case home, play, locker, results, icon }

    /// What the game tells it about a moment.
    struct Now {
        var time = 0.0  // of the song, in seconds
        var beat = 0.0
        var bass: Float = 0
        var treble: Float = 0
        var speed = 16.0  // of the tiles, per second
        var travel = 2.1
        var tiles: ArraySlice<Round.Tile> = []
        var zones: [Zone] = []
        var fever = false
        var down = [false, false]  // a finger or a raised foot
        var lift: [Float] = [0, 0]  // how much each foot moves in the camera picture
        var calm = false  // a quiet part of the song
        var dark: Float = 0  // 1 is black
    }

    var world: World { didSet { if world != oldValue { chunks = [:] } } }
    var skin: Skin
    var shot: Shot
    var reduceMotion = false
    /// Moves the picture up, to make room for the camera below it.
    var rise: Float = 0

    // What to draw.
    private(set) var frame = FrameData()
    private(set) var view = matrix_identity_float4x4
    private(set) var boxes: [Instance] = []
    private(set) var pyramids: [Instance] = []
    private(set) var rocks: [Instance] = []
    private(set) var clear: [Instance] = []  // see-through, drawn after the rest
    private(set) var shoes: [ShoePlace] = []
    private(set) var sparks: [Spark] = []

    private struct Particle {
        var kind: Spark.Kind
        var at, speed: Color3
        var size: Float
        var color: Color3
        var life, age: Float
        var pull: Float = 9
        var stretch: Float = 1
        var turn: Float = 0
        var spin: Float = 0
        var rides = false  // stays on the road while it moves
        var grows: Float = 0
        var side: Float = 1
    }
    private struct Shoe {
        var height: Float = 0
        var pitch: Float = 0
        var stomp: Float = 1  // since the last stomp, 0...1
        var glow: Float = 0
        var hop: Float = 0
    }
    private var chunks: [Int: Scenery] = [:]
    private var particles: [Particle] = []
    private var feet = [Shoe(), Shoe()]
    private var pads: [Float] = [0, 0]
    private var flash: Float = 0
    private var fever: Float = 0
    private var shake: Float = 0
    private var bright: Float = 1
    private var clock = 0.0
    private var distance = 0.0
    private var pace = 9.0
    private var eye = Color3(0, 9, 14)
    private var target = Color3(0, 0, -6)
    private var fov: Float = 1
    private var placed = false
    private var risen: Float = 0
    private var lastTime = 0.0
    private var dice = Dice("sparks")

    init(world: World = .city, skin: Skin, shot: Shot = .home) {
        self.world = world
        self.skin = skin
        self.shot = shot
    }

    private func random(_ a: Float, _ b: Float) -> Float { a + (b - a) * Float(dice.roll()) }
    private func color(_ foot: Foot) -> Color3 { foot == .left ? world.look.left : world.look.right }
    private static let pad: Float = 1.12
    private func pad(_ foot: Foot) -> Color3 { [foot == .left ? -Self.pad : Self.pad, 0.03, 0] }

    // MARK: - Things that happen

    func step(_ foot: Foot) {
        feet[foot.rawValue].stomp = 0
        pads[foot.rawValue] = max(pads[foot.rawValue], 0.7)
    }
    func hit(_ foot: Foot, _ judgement: Judgement, pair: Bool = false) {
        step(foot)
        let at = pad(foot), c = color(foot), good = Float(judgement.worth)
        pads[foot.rawValue] = 1.6 * good + 0.4
        shake = max(shake, 0.25 * good * (pair ? 1.6 : 1))
        if judgement == .perfect { flash = max(flash, 0.5) }
        particles.append(Particle(kind: .ring, at: at + [0, 0.05, 0], speed: .zero, size: 0.9, color: c * 1.2 + 0.1, life: 0.42, age: 0, pull: 0, grows: 2.6 + good))
        particles.append(Particle(kind: .glow, at: at + [0, 0.04, 0], speed: .zero, size: 1.9, color: c * (0.25 + 0.45 * good), life: 0.32, age: 0, pull: 0))
        particles.append(Particle(kind: .beam, at: at + [0, 2.2, 0], speed: .zero, size: 0.42, color: c * (0.15 + 0.35 * good), life: 0.28, age: 0, pull: 0, stretch: 5))
        particles.append(Particle(kind: .print, at: at + [0, 0.02, -0.05], speed: .zero, size: 0.95, color: c * 1.6 + 0.25, life: 1.6, age: 0, pull: 0, rides: true, side: foot == .left ? -1 : 1))
        for _ in 0..<Int(8 + 18 * good) {
            let a = random(0, 2 * .pi), v = random(1.5, 5.5)
            particles.append(Particle(kind: .star, at: at + [random(-0.5, 0.5), 0.1, random(-0.6, 0.6)], speed: [cos(a) * v * 0.6, random(3, 8.5), sin(a) * v * 0.6], size: random(0.06, 0.20), color: c * random(1.2, 2.6) + random(0, 0.6), life: random(0.35, 0.85), age: 0, pull: 14, spin: random(-6, 6)))
        }
    }
    func sustain(_ foot: Foot) {
        let at = pad(foot), c = color(foot)
        pads[foot.rawValue] = max(pads[foot.rawValue], 0.9)
        for _ in 0..<2 {
            particles.append(Particle(kind: .star, at: at + [random(-0.7, 0.7), 0.1, random(-0.8, 0.5)], speed: [random(-0.6, 0.6), random(2, 6), random(-0.5, 1)], size: random(0.05, 0.13), color: c * 2 + 0.3, life: random(0.3, 0.6), age: 0, pull: 6))
        }
    }
    func miss(_ foot: Foot) { shake = max(shake, 0.12) }
    func drop() {
        flash = 1
        shake = 1
        for foot in Foot.allCases {
            let c = color(foot)
            particles.append(Particle(kind: .ring, at: [0, 0.06, 0], speed: .zero, size: 1, color: c * 1.6, life: 0.9, age: 0, pull: 0, grows: foot == .left ? 16 : 11))
            fireworks(at: [foot == .left ? -7 : 7, random(7, 10), -24], c)
        }
    }
    func fireworks(at place: Color3, _ c: Color3) {
        for _ in 0..<70 {
            let d = normalize(Color3(random(-1, 1), random(-1, 1), random(-1, 1)) + 0.001), v = random(5, 9)
            particles.append(Particle(kind: .star, at: place, speed: d * v, size: random(0.15, 0.42), color: c * random(1.5, 3) + 0.3, life: random(0.9, 1.7), age: 0, pull: 3.5))
        }
    }
    func startFever() {
        flash = 1
        confetti(90)
    }
    func confetti(_ count: Int) {
        let look = world.look
        for _ in 0..<count {
            let c = [look.left, look.right, look.accent, Color3(1.5, 1.3, 0.4)][dice.pick(4)]
            particles.append(Particle(kind: .confetti, at: [random(-3.4, 3.4), random(4.5, 9), random(-9, 2)], speed: [random(-1, 1), random(-1.5, 0.5), random(-0.5, 1.5)], size: random(0.05, 0.10), color: c, life: random(1.8, 3.4), age: 0, pull: 1.6, stretch: random(0.5, 1.8), turn: random(0, 6), spin: random(-9, 9)))
        }
    }
    /// Starts over with an empty road, and flies the camera in.
    func begin(_ shot: Shot, fly: Bool = true) {
        self.shot = shot
        particles = []
        feet = [Shoe(), Shoe()]
        (fever, flash, shake) = (0, 0, 0)
        if fly {
            eye = [0, 13, 20]
            target = [0, 0, -30]
            placed = true
        }
    }

    // MARK: - Every frame

    func advance(_ passed: Double, _ now: Now, aspect: Float) {
        let dt = Float(min(0.1, max(0, passed)))
        clock += Double(dt)
        let look = world.look
        func ease(_ a: Float, _ b: Float, _ rate: Float) -> Float { a + (b - a) * (1 - exp(-rate * dt)) }
        func ease3(_ a: Color3, _ b: Color3, _ rate: Float) -> Color3 { a + (b - a) * (1 - exp(-rate * dt)) }

        // The road runs as fast as the tiles. In the menus it strolls.
        let before = distance
        if shot == .play {
            let moved = now.time - lastTime
            distance += moved > -1 && moved < 1 ? moved * now.speed : Double(dt) * now.speed
        } else {
            pace = Double(ease(Float(pace), shot == .home ? 7 : shot == .results ? 3 : 1.2, 2))
            distance += pace * Double(dt)
        }
        lastTime = now.time
        let moved = Float(distance - before)

        let phase = Float(now.beat - now.beat.rounded(.down))
        let pulse = pow(1 - phase, 2.4)
        fever = ease(fever, now.fever ? 1 : 0, 5)
        flash = ease(flash, 0, 5)
        shake = ease(shake, 0, 8)
        bright = ease(bright, (now.calm ? 0.78 : 1) * (1 - now.dark), now.dark > 0 ? 9 : 3)
        for i in 0..<2 { pads[i] = ease(pads[i], now.down[i] ? 0.55 : 0, 7) }

        // Camera. A narrow screen needs more distance to see the whole road.
        let sway = reduceMotion ? 0 : Float(sin(clock * 0.37)), t = Float(clock)
        var wantEye: Color3, wantTarget: Color3, wantFov: Float
        switch shot {
        case .play:
            wantFov = 1.02 + 0.10 * fever - 0.02 * pulse
            let wide = 2.62 / (tan(1.02 / 2) * aspect)
            wantEye = [0.25 * sway, 0.56 * wide, 0.84 * wide]
            wantTarget = [0.12 * sway, 0.3, -7.2]
        case .home:
            wantFov = 0.98
            wantEye = [0.45 * sin(t * 0.21), 1.0 + 0.12 * sin(t * 0.3), 5.9]
            wantTarget = [0, 0.25, -2]
        case .locker:
            wantFov = 0.72
            wantEye = [0, 1.55, 4.9]
            wantTarget = [0, 0.05, 0]
        case .icon:
            wantFov = 0.60
            wantEye = [0.25, 0.85, 3.35]
            wantTarget = [0, 0.66, -2]
        case .results:
            wantFov = 1.0
            wantEye = [3.2 * sin(t * 0.15), 3.4, 7.5]
            wantTarget = [0, 3.0, -8]
        }
        if !placed {
            (eye, target, fov) = (wantEye, wantTarget, wantFov)
            placed = true
        }
        eye = ease3(eye, wantEye, 2.6)
        target = ease3(target, wantTarget, 3)
        fov = ease(fov, wantFov, 5)
        let bend = SIMD2<Float>(
            reduceMotion ? 0 : 0.0021 * Float(sin(distance * 0.0071)) + 0.0010 * Float(sin(distance * 0.0173 + 1)),
            -0.0004 + 0.0011 * Float(sin(distance * 0.0049 + 2)))
        let jolt = reduceMotion ? 0 : shake * 0.16
        let from = eye + Color3(sin(t * 61) * jolt, sin(t * 73 + 1) * jolt + (shot == .play ? 0.07 * pulse * (0.4 + now.bass) : 0), 0)
        let roll = (shot == .play ? -bend.x * 22 : 0) + sin(t * 47) * jolt * 0.06
        view = lookAt(from, target, roll: roll)
        risen = ease(risen, rise, 4)
        var projection = perspective(fov * (1 + 0.35 * risen), aspect, 0.1, 420)
        projection.columns.2.y = -risen

        frame.viewProjection = projection * view
        frame.inverse = frame.viewProjection.inverse
        frame.eye = SIMD4(from, Float(clock.truncatingRemainder(dividingBy: 1000)))
        frame.bend = SIMD4(bend.x, bend.y, Float(distance), Float(now.beat.truncatingRemainder(dividingBy: 64)))
        frame.sound = SIMD4(now.bass, now.treble, pulse, fever)
        frame.look = SIMD4(Float(world.index), aspect, flash, bright)
        frame.top = SIMD4(look.top, 0)
        frame.middle = SIMD4(look.middle, 0)
        frame.low = SIMD4(look.low, 0)
        frame.sun = SIMD4(look.sun, 0)
        frame.fog = SIMD4(look.fog, look.density)
        frame.light = SIMD4(look.light, look.ambient)
        frame.left = SIMD4(look.left, 0)
        frame.right = SIMD4(look.right, 0)
        frame.accent = SIMD4(look.accent, 0)
        frame.pads = SIMD4(pads[0], pads[1], 0, 0)
        frame.skin = (skin.sole, skin.upper, skin.cap, skin.stripes, skin.laces, skin.inside)

        boxes.removeAll(keepingCapacity: true)
        pyramids.removeAll(keepingCapacity: true)
        rocks.removeAll(keepingCapacity: true)
        clear.removeAll(keepingCapacity: true)
        shoes.removeAll(keepingCapacity: true)
        sparks.removeAll(keepingCapacity: true)
        scenery()
        if shot == .play {
            pads(now, pulse)
            tiles(now)
        }
        shoes(now, dt, phase)
        particles(dt, moved)
    }

    private func scenery() {
        let size = Double(Scenery.length)
        let near = Int((distance / size).rounded(.down)) - 1, far = near + 9
        for n in near...far {
            let chunk = chunks[n] ?? Scenery(world, n)
            chunks[n] = chunk
            let z = Float(distance - Double(n) * size)
            func add(_ from: [Instance], to list: inout [Instance]) {
                for var i in from {
                    i.place.z += z
                    if i.place.z - i.size.z < 12 { list.append(i) }
                }
            }
            add(chunk.boxes, to: &boxes)
            add(chunk.pyramids, to: &pyramids)
            add(chunk.rocks, to: &rocks)
        }
        chunks = chunks.filter { $0.key >= near && $0.key <= far }
    }

    /// Where to land.
    private func pads(_ now: Now, _ pulse: Float) {
        for foot in Foot.allCases {
            let c = color(foot), p = pad(foot), glow = 0.6 + 0.5 * pulse + 1.0 * pads[foot.rawValue]
            let w: Float = 0.98, h: Float = 0.80, line: Float = 0.035
            for s in [Float(-1), 1] {
                boxes.append(Instance(p + [s * w, 0.02, 0], [line, 0.03, h + line], c, glow: glow, corner: 0.03, material: .light))
                boxes.append(Instance(p + [0, 0.02, s * h], [w + line, 0.03, line], c, glow: glow, corner: 0.03, material: .light))
            }
            sparks.append(Spark(.glow, p + [0, 0.02, 0], size: 1.9, c * (0.06 + 0.20 * pads[foot.rawValue] + 0.06 * pulse)))
        }
    }

    private func tiles(_ now: Now) {
        let speed = Float(now.speed)
        for tile in now.tiles {
            let n = tile.note, foot = n.foot
            let wait = Float(n.time - now.time)
            if wait > Float(now.travel) * 1.12 { break }
            let c = color(foot)
            let seed: Float = (foot == .left ? 0 : 0.5) + (n.pair ? 0.15 : 0)
            let arrive = min(1, (Float(now.travel) * 1.12 - wait) * 3.5)  // grows out of the haze
            var head = -wait * speed
            var length = Float(n.length) * speed
            var glow: Float = 0.85, height: Float = 0.11, width: Float = 0.98, deep: Float = 0.72, y: Float = 0.12
            if tile.active {  // being held
                length = max(0, Float(n.end - now.time) * speed)
                head = 0
                glow = 1.5 + 0.3 * Float(sin(now.time * 40))
                y = 0.09
            } else if tile.done {
                let age = Float(now.time - (tile.at ?? now.time))
                if tile.hit == .miss || tile.hit == nil {  // falls through the road
                    if age > 0.5 { continue }
                    glow = 0.12
                    y = 0.12 - age * age * 9
                } else {  // bursts
                    if n.isHold { continue }
                    if age > 0.16 { continue }
                    let k = age / 0.16
                    head = 0
                    glow = 1.5 * (1 - k)
                    width *= 1 + 0.35 * k
                    deep *= 1 + 0.35 * k
                    height *= 1 - 0.8 * k
                    y = 0.06
                }
            }
            if head > 8 { continue }
            width *= 0.6 + 0.4 * arrive
            let half = deep + length / 2
            boxes.append(Instance([pad(foot).x, y + (1 - arrive) * 1.2, head - length / 2], [width, height, half], c, glow: glow, corner: 0.1, material: .tile, seed: seed))
            if !tile.done {
                sparks.append(Spark(.glow, [pad(foot).x, 0.03, head], size: 1.5, c * 0.2 * arrive))
                if length > 0.5 {  // the far end of a hold
                    sparks.append(Spark(.glow, [pad(foot).x, 0.03, head - length], size: 1.3, c * 0.18 * arrive))
                }
            }
            if n.pair && foot == .left && !tile.done && !tile.active {  // both at once
                boxes.append(Instance([0, y + 0.02, head], [0.2, 0.05, 0.10], [1.5, 1.3, 0.5], glow: 1.3, corner: 0.04, material: .light))
            }
        }
        for zone in now.zones {
            let from = -Float(zone.from - now.time) * speed, to = -Float(zone.to - now.time) * speed
            if from < -speed * Float(now.travel) * 1.15 || to > 7 { continue }
            let front = min(from, 5), back = max(to, -speed * Float(now.travel) * 1.15)
            guard front > back + 0.1 else { continue }
            let c: Color3 = zone.kind == .freeze ? [0.35, 1.0, 1.5] : [1.6, 1.0, 0.12]
            clear.append(Instance([0, 0.05, (front + back) / 2], [2.16, 0.04, (front - back) / 2], c, glow: 0.5, corner: 0.03, material: .zone, seed: zone.kind == .freeze ? 0 : 1))
        }
    }

    private func shoes(_ now: Now, _ dt: Float, _ phase: Float) {
        let t = Float(clock)
        for foot in Foot.allCases {
            let i = foot.rawValue, side: Float = foot == .left ? -1 : 1
            var place = Color3.zero, turn: Float = 0, scale: Float = 1.5, height: Float = 0, pitch: Float = 0, glow: Float = 0
            switch shot {
            case .play:
                // The shoe lifts when its tile comes close, and stomps when the player does.
                var coming: Float = 0, holds = false
                for tile in now.tiles where tile.note.foot == foot {
                    if tile.active { holds = true }
                    if tile.done || tile.active { continue }
                    let wait = Float(tile.note.time - now.time)
                    if wait < -0.1 { continue }
                    if wait < 0.30 { coming = sin(min(1, (0.30 - max(0, wait)) / 0.30) * .pi * 0.72) }
                    break
                }
                let moving = max(now.lift[i], coming)
                feet[i].stomp = min(1, feet[i].stomp + dt / 0.22)
                let down = feet[i].stomp < 1 || holds || now.down[i]
                let want = down ? 0 : 0.52 * moving
                feet[i].height += (want - feet[i].height) * (1 - exp(-(down ? 46 : 24) * dt))
                feet[i].pitch += ((down ? 0 : -0.42 * moving) - feet[i].pitch) * (1 - exp(-26 * dt))
                feet[i].glow += ((holds ? 1 : 0) - feet[i].glow) * (1 - exp(-12 * dt))
                // Squash a little on the landing.
                let squash = feet[i].stomp < 1 ? sin(feet[i].stomp * .pi) * 0.05 : 0
                place = [side * Self.pad, 0.06 + feet[i].height - squash, 0.05]
                scale = 1.9
                height = 0
                pitch = feet[i].pitch
                turn = -side * 0.10
                glow = feet[i].glow + 0.3 * pads[i]
            case .home:
                // A little dance: every beat one foot, with a jump now and then.
                let beat = Int(now.beat.rounded(.down)), bar = (beat / 4) % 4
                let mine = bar == 3 ? beat % 2 == 1 : beat % 2 == i
                let k = sin(min(1, phase / 0.62) * .pi)
                height = mine ? 0.42 * k : 0
                pitch = mine ? -0.5 * sin(min(1, phase / 0.62) * 2 * .pi) * 0.7 : 0
                let twist = sin(Float(now.beat) * .pi / 4) * 0.28
                place = [side * (0.56 + (mine && bar == 1 ? 0.42 * k : 0)), 0.02, 0.5]
                turn = -side * 0.16 + twist
                scale = 1.5
                glow = mine && phase < 0.9 && phase > 0.55 ? 0.5 : 0
            case .locker:
                let a = t * 0.55
                let p = Color3(side * 0.42, 0, 0)
                place = [p.x * cos(a) + p.z * sin(a), 0.16 + 0.06 * sin(t * 1.6 + side), -p.x * sin(a) + p.z * cos(a)]
                turn = a
                scale = 1.62
                pitch = 0
            case .icon:
                if foot == .left { continue }
                place = [0.02, 0.36, 0.1]
                turn = 1.02
                pitch = -0.20
                scale = 1.62
            case .results:
                let k = abs(sin(Float(now.beat) * .pi))
                place = [side * 0.6, 0.02, 1.2]
                height = 0.5 * k
                pitch = -0.25 * k
                turn = -side * 0.2
            }
            place.y += height
            shoes.append(ShoePlace(place: SIMD4(place, turn), pose: SIMD4(side, pitch, scale, glow)))
            // Light under the shoe, its shadow in this world.
            sparks.append(Spark(.glow, [place.x, 0.04, place.z], size: 0.95 + 0.4 * height, color(foot) * 0.16))
        }
        if shot == .icon {
            boxes.append(Instance([0, 0.10, 0.05], [0.80, 0.07, 0.62], world.look.left, glow: 1.0, corner: 0.1, turn: 0.35, material: .light))
            sparks.append(Spark(.ring, [0, 0.06, 0.05], size: 1.5, world.look.accent * 1.4, progress: 0.8))
        }
        if shot == .locker {
            sparks.append(Spark(.ring, [0, 0.03, 0], size: 1.75, world.look.accent * 1.2, progress: 0.9))
            sparks.append(Spark(.glow, [0, 0.02, 0], size: 2.6, world.look.accent * 0.25))
        }
    }

    private func particles(_ dt: Float, _ moved: Float) {
        for i in particles.indices {
            particles[i].age += dt
            particles[i].speed.y -= particles[i].pull * dt
            particles[i].at += particles[i].speed * dt
            particles[i].turn += particles[i].spin * dt
            if particles[i].rides { particles[i].at.z += moved * 0.35 }
            if particles[i].at.y < 0.05 && particles[i].speed.y < 0 {  // bounces off the road
                particles[i].at.y = 0.05
                particles[i].speed *= [0.6, -0.35, 0.6]
            }
        }
        particles.removeAll { $0.age >= $0.life }
        if particles.count > 900 { particles.removeFirst(particles.count - 900) }
        for p in particles {
            let k = p.age / p.life, fade = p.kind == .ring || p.kind == .print ? 1 - k : 1 - k * k
            let size = p.size + p.grows * (1 - pow(1 - k, 3))
            sparks.append(Spark(p.kind, p.at, size: size, p.color * fade, stretch: p.stretch, turn: p.turn, progress: k, side: p.side))
        }
        // Dust in the air shows the speed.
        let look = world.look
        for i in 0..<46 {
            let a = Float(i) * 2.399, r = 2.6 + Float(i % 9) * 0.95
            let z = (Float(i) * 3.7 + Float(distance.truncatingRemainder(dividingBy: 92))).truncatingRemainder(dividingBy: 92) - 84
            let y = abs(sin(a)) * r + 0.3
            sparks.append(Spark(.soft, [cos(a) * r, y, z], size: 0.055 + 0.05 * Float(i % 3), (i % 2 == 0 ? look.sun : look.accent) * (0.5 + 0.7 * frame.sound.y), stretch: 1 + 3 * fever))
        }
    }
}
