import Foundation

enum Judgement: Int, Codable, CaseIterable {
    case perfect, great, good, miss
    var title: String { ["Perfect", "Great", "Good", "Miss"][rawValue] }
    var worth: Double { [1, 0.8, 0.5, 0][rawValue] }
}

/// One song being played: which tile a step belongs to and what it is worth.
/// Times are in seconds of the song, as the player hears it.
final class Round {
    enum Event: Equatable {
        case hit(Foot, Judgement, late: Double, hold: Bool, pair: Bool)
        case held(Foot)
        case letGo(Foot)
        case miss(Foot)
        case stray(Foot, wrong: Bool)
        case fever(Bool)
        case zone(Zone.Kind, from: Double, to: Double)
        case froze
        case moved
        case shuffle(Int)
        case shuffled(Bool)
        case failed
    }
    struct Tile {
        var note: Note
        var done = false
        var active = false
        var hit: Judgement?
        /// When it was hit, for the drawing.
        var at: Double?
        fileprivate var offset: Double?
        fileprivate var landing = false
        fileprivate var released: Double?
    }
    struct Rules {
        var level: Level
        var camera: Bool
        var windows = 1.0  // smaller in some challenges
        var toll = 1.0  // what mistakes cost, compared to other songs
        /// How much energy a mistake costs, and what a perfect step gives back.
        /// Nobody survives 15, 10, 8 or 6 misses in a row.
        /// The camera misses some steps that the player did, so there it costs less.
        var loss: Double { [0.07, 0.1, 0.13, 0.17][level.index] * toll * (camera ? 0.7 : 1) }
        var gain: Double { [0.035, 0.025, 0.018, 0.014][level.index] }
    }

    let rules: Rules
    let chart: Chart
    var report: (Event) -> Void = { _ in }
    private(set) var tiles: [Tile]
    private(set) var score = 0
    private(set) var combo = 0
    private(set) var longest = 0
    private(set) var counts = [0, 0, 0, 0]
    private(set) var strays = 0
    private(set) var steps = 0  // everything the feet did, for the statistics
    private(set) var charge = 0.0  // how full the fever meter is
    private(set) var feverUntil = -Double.infinity
    private(set) var energy = 1.0
    private(set) var failed = false
    private(set) var continued = 0
    private(set) var zone: Zone?
    private(set) var zoneCount = 0
    private(set) var bonuses = 0
    private var broken = false
    private var nextZone = 0
    private var first = 0  // everything before it is over
    private var going: [Int?] = [nil, nil]  // the tile each moving foot set off for
    private var now = 0.0

    init(chart: Chart, rules: Rules) {
        self.chart = chart
        self.rules = rules
        tiles = chart.notes.map { Tile(note: $0) }
    }

    var window: Double { rules.level.window * rules.windows }
    var isFever: Bool { now < feverUntil }
    var multiplier: Int { (combo >= 50 ? 4 : combo >= 25 ? 3 : combo >= 10 ? 2 : 1) * (isFever ? 2 : 1) }
    var played: Int { counts.reduce(0, +) }
    /// From 0 to 1, over everything that has passed so far.
    var accuracy: Double {
        let total = Double(played) + 0.4 * Double(strays)
        guard total > 0 else { return 0 }
        return Judgement.allCases.reduce(0) { $0 + $1.worth * Double(counts[$1.rawValue]) } / total
    }
    var fullCombo: Bool { counts[3] == 0 && played == tiles.count && strays == 0 }
    var stars: Int {
        guard !failed, played > 0 else { return 0 }
        return accuracy >= 0.88 ? 3 : accuracy >= 0.74 ? 2 : accuracy >= 0.5 ? 1 : 0
    }
    /// A zone that wants many steps, not exact ones.
    func shuffleGoal(_ z: Zone) -> Int {
        let pace = [0, 2.6, 3.4, 4.2][rules.level.index] * (rules.camera ? 0.85 : 1)
        return max(3, Int(((z.to - z.from) * pace).rounded()))
    }

    private func nearest(_ time: Double, _ foot: Foot) -> Int? {
        var best: Int?
        var gap = window
        for i in first..<tiles.count {
            let t = tiles[i]
            if t.note.time > time + window { break }
            if t.done || t.active || t.note.foot != foot { continue }
            let d = abs(t.note.time - time)
            if d <= gap, best == nil || d < gap { best = i; gap = d }
        }
        return best
    }
    private func judge(_ offset: Double) -> Judgement {
        let d = abs(offset) / rules.windows
        return d <= rules.level.perfect ? .perfect : d <= rules.level.great ? .great : .good
    }

    // MARK: - Energy

    /// A mistake.
    private func drain(_ share: Double = 1) {
        guard !failed else { return }
        energy -= share * rules.loss
        if energy > 1e-9 { return }
        energy = 0
        failed = true
        report(.failed)
    }
    private func fill(_ amount: Double) { energy = min(1, energy + amount) }
    /// Another chance, right where the song stopped.
    func revive() {
        guard failed else { return }
        (failed, energy, combo) = (false, 1, 0)
        continued += 1
        rest()
    }
    /// The song stops for a while. Nobody has to hold a tile until it goes on.
    func rest() {
        for i in first..<tiles.count where tiles[i].active {
            tiles[i].active = false
            tiles[i].done = true
        }
    }

    // MARK: - Touch

    /// Returns whether the press belongs to a tile.
    @discardableResult
    func press(_ foot: Foot, at time: Double) -> Bool {
        if failed { return false }
        steps += 1
        if let zone, time >= zone.from, time <= zone.to {
            if zone.kind == .shuffle { shuffleStep() } else if time > zone.from + 0.15 { move() }
            return true
        }
        guard let i = nearest(time, foot) else {
            stray(foot, time)
            return false
        }
        tiles[i].offset = time - tiles[i].note.time
        finish(i, judge(tiles[i].offset!))
        if tiles[i].note.isHold {
            tiles[i].done = false
            tiles[i].active = true
        }
        return true
    }
    private func stray(_ foot: Foot, _ time: Double) {
        let wrong = nearest(time, foot.other) != nil
        guard let start = chart.notes.first?.time, let end = chart.notes.last?.time else { return }
        let strict = rules.level != .easy && time >= start - window && time < end + window
        if strict {
            combo = 0
            strays += 1
        }
        if strict || wrong { report(.stray(foot, wrong: wrong)) }
        if strict { drain(0.3) }
    }

    // MARK: - Camera

    /// Takes what both feet do in one picture. `heard` turns the time of a
    /// picture, in ms, into the spot in the song the player heard then.
    func track(_ feet: [Motion.Foot], heard: (Double) -> Double, timing: Timing) {
        for (i, foot) in feet.enumerated() where !failed {
            let side = Foot(rawValue: i)!
            if foot.started && foot.fresh { steps += 1 }
            if let zone {
                let time = heard(foot.seen) - timing.offset
                if zone.kind == .shuffle {
                    if foot.started, time >= zone.from - 0.1, time <= zone.to + 0.1 { shuffleStep() }
                } else if foot.moving, foot.level >= max(4, 1.2 * foot.need), time > zone.from + 0.5, time < zone.to - 0.55 {
                    // Slow feet set off half a second before they land on the drop.
                    move()
                }
            }
            if foot.level > 2 * feet[1 - i].level { lifted(side, heard(foot.seen) - timing.offset, foot.level) }
            if foot.started { going[i] = step(side, at: heard(foot.began) - timing.offset, landing: false) }
            if let landed = foot.landed {
                let beat = heard(landed), offset = timing.offset
                // Learn from landings, unless this player steps off on the beat.
                if going[i].map({ judge(tiles[$0].offset ?? 1) != .perfect }) ?? true {
                    timing.learn(tiles[first...].lazy.map(\.note), side, beat)
                }
                _ = step(side, at: beat - offset, landing: true)
                going[i] = nil
            } else if foot.moving {
                moving(side, heard(foot.seen) - timing.offset)
            }
        }
    }
    /// Is it time for a step with both feet?
    func wantsBoth(at time: Double) -> Bool {
        for i in first..<tiles.count {
            let n = tiles[i].note
            if n.time > time + window + 0.25 { return false }
            if n.pair && n.time > time - window - 0.1 { return true }
        }
        return zone?.kind == .shuffle
    }
    /// A step counts by the moment the foot sets off or the moment it lands,
    /// whichever is closer to the beat. Other movement costs nothing.
    private func step(_ foot: Foot, at time: Double, landing: Bool) -> Int? {
        guard let i = nearest(time, foot) else { return nil }
        let offset = time - tiles[i].note.time
        if tiles[i].offset == nil || abs(offset) < abs(tiles[i].offset!) {
            tiles[i].offset = offset
            tiles[i].landing = landing
        }
        // An early step can still get better, a late one cannot.
        if judge(tiles[i].offset!) == .perfect || offset > 0 { land(i) }
        return i
    }
    /// A foot that is on the move while its tile arrives has made that step,
    /// however long the movement takes.
    private func moving(_ foot: Foot, _ time: Double) {
        for i in first..<tiles.count {
            let t = tiles[i]
            if t.note.time > time { break }
            if t.done || t.active || t.note.foot != foot || time > t.note.time + window { continue }
            if t.offset == nil { tiles[i].offset = window }
        }
    }
    /// A foot that clearly moves on its own in the middle of a hold was not
    /// kept down. While the other foot steps, its movement shows on both sides.
    private func lifted(_ foot: Foot, _ time: Double, _ level: Double) {
        guard level >= 4, let i = tiles.indices[first...].first(where: { tiles[$0].active && tiles[$0].note.foot == foot }) else { return }
        let n = tiles[i].note
        if time < n.time + 0.45 || time > n.end - 0.35 { return }
        if tiles[first...].contains(where: { $0.note.foot != foot && abs($0.note.time - time) < 0.3 }) { return }
        tiles[i].active = false
        tiles[i].done = true
        report(.letGo(foot))
        drain(0.5)
    }
    private func land(_ i: Int) {
        finish(i, judge(tiles[i].offset ?? window))
        if tiles[i].note.isHold {
            tiles[i].done = false
            tiles[i].active = true
        }
    }

    // MARK: - Time

    /// Call this for every frame. `down` says which sides are touched.
    func update(_ time: Double, down: [Bool] = [false, false], grace: Double = 0) {
        if failed { return }
        let wasFever = isFever
        now = time
        if wasFever && !isFever { report(.fever(false)) }
        updateZones(time, grace)
        for i in first..<tiles.count {
            let n = tiles[i].note
            if failed || n.time > time + window { break }
            if tiles[i].done { continue }
            if tiles[i].active {
                if rules.camera {
                    if time >= n.end { complete(i) }
                } else if time >= n.end - 0.12 {
                    complete(i)
                } else if down[n.foot.rawValue] {
                    tiles[i].released = nil
                } else if let released = tiles[i].released {
                    if time - released >= 0.12 {
                        tiles[i].active = false
                        tiles[i].done = true
                        combo = 0
                        report(.letGo(n.foot))
                        drain()
                    }
                } else {
                    tiles[i].released = time
                }
            } else if rules.camera, tiles[i].offset != nil {
                // Wait for the landing, it may turn a good step into a perfect one.
                if time > n.time + rules.level.perfect + grace { land(i) }
            } else if time > n.time + window + grace {
                finish(i, .miss)
            }
        }
        while first < tiles.count, tiles[first].done, tiles[first].note.end < time - 1 { first += 1 }
    }
    private func complete(_ i: Int) {
        tiles[i].active = false
        tiles[i].done = true
        add(50)
        report(.held(tiles[i].note.foot))
    }
    private func finish(_ i: Int, _ j: Judgement) {
        tiles[i].done = true
        tiles[i].hit = j
        tiles[i].at = now
        counts[j.rawValue] += 1
        let n = tiles[i].note
        if j == .miss {
            combo = 0
            charge = max(0, charge - 0.08)
            report(.miss(n.foot))
            drain()
            return
        }
        combo += 1
        longest = max(longest, combo)
        fill(rules.gain * j.worth)
        add([100, 75, 50][j.rawValue])
        if !isFever {
            charge += 0.032 * j.worth
            if charge >= 1 {
                charge = 0
                feverUntil = now + 10
                report(.fever(true))
            }
        }
        let late = rules.camera && !tiles[i].landing ? 0 : tiles[i].offset ?? 0
        report(.hit(n.foot, j, late: late, hold: n.isHold, pair: n.pair))
    }
    private func add(_ points: Int) { score += points * multiplier }

    // MARK: - Zones

    private func updateZones(_ time: Double, _ grace: Double) {
        if zone == nil, nextZone < chart.zones.count, time >= chart.zones[nextZone].from {
            let z = chart.zones[nextZone]
            zone = z
            nextZone += 1
            zoneCount = 0
            broken = false
            report(.zone(z.kind, from: z.from, to: z.to))
        }
        guard let z = zone, time > z.to + grace else { return }
        zone = nil
        switch z.kind {
        case .freeze:
            if !broken {
                bonuses += 1
                add(250)
                fill(0.1)
                report(.froze)
            }
        case .shuffle:
            let done = zoneCount >= shuffleGoal(z)
            if done {
                bonuses += 1
                add(250)
                fill(0.1)
            }
            report(.shuffled(done))
            if !done { drain(0.5) }
        }
    }
    private func move() {
        guard !broken else { return }
        broken = true
        report(.moved)
        drain()
    }
    private func shuffleStep() {
        zoneCount += 1
        add(25)
        report(.shuffle(zoneCount))
    }
}

/// Every phone shows camera frames a little late, and every player steps a
/// little early. This learns that difference from the player's own steps.
final class Timing {
    private static let limit = 0.18
    private(set) var offset: Double
    private var recent: [(gap: Double, foot: Foot, tile: Double)] = []
    init(_ offset: Double) { self.offset = max(-Self.limit, min(Self.limit, offset)) }

    /// `time` is the moment of a step before any correction.
    func learn<S: Sequence>(_ notes: S, _ foot: Foot, _ time: Double) where S.Element == Note {
        var a = Double.infinity, b = Double.infinity, tile = 0.0  // the two closest tiles
        for n in notes where n.foot == foot {
            if n.time > time + 2 { break }
            let gap = time - n.time - offset
            if abs(gap) < abs(a) { b = a; a = gap; tile = n.time } else if abs(gap) < abs(b) { b = gap }
        }
        // Skip steps that could belong to either of two tiles.
        guard abs(a) <= 0.23, abs(b) >= abs(a) * 1.8 else { return }
        // A foot stands still for a moment at the top of a lift. What looks like
        // a landing there is corrected by the real one that follows.
        if let i = recent.lastIndex(where: { $0.foot == foot }), recent[i].tile == tile { recent.remove(at: i) }
        recent.append((a + offset, foot, tile))
        if recent.count > 14 { recent.removeFirst() }
        guard recent.count >= 4 else { return }
        let goal = max(-Self.limit, min(Self.limit, recent.map(\.gap).sorted()[recent.count / 2]))
        offset += (goal - offset) * 0.25
    }
}
