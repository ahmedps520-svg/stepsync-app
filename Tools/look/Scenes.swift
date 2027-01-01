import Foundation

/// Moments of the game to look at, made without the app.
struct Still {
    var name: String
    var show: Show
    var camera: [Double]?  // how high the drawn feet are
}
let points = (width: Float(393), height: Float(852)), density: Float = 3

// A few tiles of every kind.
private func sample(_ now: Double) -> [Note] {
    [
        Note(time: now + 0.02, foot: .left), Note(time: now + 0.34, foot: .right), Note(time: now + 0.62, foot: .left, pair: true), Note(time: now + 0.62, foot: .right, pair: true),
        Note(time: now + 0.9, foot: .right, length: 0.8), Note(time: now + 1.1, foot: .left), Note(time: now + 1.35, foot: .left), Note(time: now + 1.85, foot: .left),
    ]
}
private func moment(
    _ name: String, _ world: World, _ shot: Show.Shot, sneaker: String = "first", at start: Double = 31.2, mood: Mood = .verse, zones: [Zone] = [], fever: Bool = false, camera: [Double]? = nil, drop: Bool = false, scatter: Int = 0, locked: Bool = false, energy: Float = 1, lost: Double? = nil, sore: Bool = false
) -> Still {
    let show = Show(world: world, sneaker: sneaker, shot: shot)
    show.low = [.check: 610]
    show.locked = locked
    show.triumph = scatter > 0
    show.sore = sore
    let end = start + 0.5
    let round = Round(chart: Chart(notes: zones.isEmpty ? sample(end) : [], zones: zones.map { Zone(kind: $0.kind, from: end + $0.from, to: end + $0.to) }, length: 90), rules: .init(level: .normal, camera: false))
    round.report = { event in if case .hit(let foot, let judgement, _, _, _) = event { show.hit(foot, judgement) } }
    var time = start - 3, pressed = false
    while time < end + 0.05 {
        round.update(time)
        if !pressed, time >= end {
            pressed = true
            if shot == .play, zones.isEmpty { round.press(.left, at: end + 0.02) }
            if shot == .check { show.step(.left, at: [0.27, 0.36]) }
            if drop { show.drop() }
        }
        if scatter > 0, abs(time - start) < 1.0 / 120 { show.scatter(scatter) }
        var now = Show.Now()
        (now.time, now.beat, now.bass, now.mood) = (time, time * 2, 0.7, mood)
        (now.tiles, now.zones, now.fever, now.lift) = (shot == .play ? round.tiles[...] : [], round.chart.zones, fever, [pressed ? 0 : 1, 1])
        (now.moving, now.lively) = (shot == .play, shot != .play)
        (now.energy, now.lost) = (energy, lost.map { time > end + 0.05 - $0 } ?? false)
        if now.lost { now.moving = false }
        if let camera { now.film = Film(light: 1, glow: camera.map { $0 > 0 ? 0.9 : 0 }, focus: 0.58) }
        show.advance(1.0 / 60, now, width: points.width, height: points.height, density: density)
        time += 1.0 / 60
    }
    return Still(name: name, show: show, camera: camera)
}
func moments() -> [Still] {
    var all = World.allCases.enumerated().map { i, world in moment("world-\(i)-\(world.rawValue)", world, .play, sneaker: Shoes.all[i].id, at: 31.2 + 7 * Double(i), mood: i % 3 == 1 ? .peak : .verse) }
    all += [
        moment("fever", .city, .play, at: 20, fever: true), moment("camera", .city, .play, at: 12, camera: [0.9, 0]), moment("camera-fever", .sunset, .play, at: 12, fever: true, camera: [0, 0]),
        moment("check", .city, .check, at: 12, camera: [0.9, 0]), moment("freeze", .ice, .play, at: 12, zones: [Zone(kind: .freeze, from: 0.3, to: 1.4)]), moment("freeze-now", .lava, .play, at: 12, zones: [Zone(kind: .freeze, from: -0.3, to: 1)]),
        moment("shuffle", .city, .play, at: 14, zones: [Zone(kind: .shuffle, from: -0.2, to: 1.4)], drop: true), moment("home", .desert, .home, at: 20.3), moment("mine", .stage, .mine, at: 20.3),
        moment("results", .sky, .results, at: 20.3, scatter: 16), moment("shoes", .orbit, .shoes, sneaker: "circuit", at: 20), moment("shoes-locked", .orbit, .shoes, sneaker: "gold", at: 20, locked: true), moment("plain", .ice, .plain, at: 20),
    ]
    // Losing, from the first red to the closed picture.
    all += [
        moment("energy-35", .city, .play, at: 20, energy: 0.35), moment("energy-10", .city, .play, at: 20, energy: 0.1), moment("energy-10-camera", .sunset, .play, at: 12, camera: [0.9, 0], energy: 0.1),
        moment("closing", .lava, .play, at: 20, energy: 0, lost: 0.35), moment("closed", .ice, .play, at: 20, energy: 0, lost: 1.2), moment("results-lost", .desert, .results, at: 20.3, sore: true),
    ]
    return all
}
