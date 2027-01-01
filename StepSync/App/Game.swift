import Foundation
import Observation
import UIKit

/// What is about to be played.
struct Plan: Equatable {
    var song: Song
    var level: Level
    var input: Save.Settings.Input
    var stage: Stage?
    var daily = false
    var first = false  // the very first round explains itself

    var rate: Double { stage?.twist == .fast ? 1.12 : 1 }
    var canFail: Bool { stage?.twist == .boss }
    var windows: Double { stage?.twist == .sharp ? 0.72 : 1 }
}

/// How it went.
struct Outcome: Equatable {
    var plan: Plan
    var passed: Bool
    var score: Int
    var stars: Int
    var accuracy: Double
    var combo: Int
    var counts: [Int]
    var steps: Int
    var fevers: Int
    var zones: Int
    var holds: Int
    var full: Bool
    var seconds: Double
    /// Seconds the steps were late on average, early ones are negative.
    var late: Double
}

/// One game, from the camera check to the last tile.
@MainActor @Observable
final class Game {
    enum Phase: Equatable { case loading, check, counting, playing, paused, over }
    struct Verdict: Equatable {
        var id = 0
        var foot: Foot
        var title: String
        var hint: String?
        var judgement: Judgement?
    }
    struct Banner: Equatable {
        enum Kind { case fever, freeze, shuffle, good, bad, drop }
        var id: Int
        var kind: Kind
        var title: String
        var text: String?
    }

    let plan: Plan
    private(set) var phase = Phase.loading
    private(set) var problem: String?
    private(set) var score = 0
    private(set) var combo = 0
    private(set) var multiplier = 1
    private(set) var charge = 0.0
    private(set) var isFever = false
    private(set) var energy = 0.7
    private(set) var progress = 0.0
    private(set) var verdict: Verdict?
    private(set) var banner: Banner?
    private(set) var count: Int?
    private(set) var failed = false
    /// Which feet showed a step in the check before the song.
    private(set) var checked = [false, false]
    private(set) var dark = false
    private(set) var shaky = false
    private(set) var outcome: Outcome?

    @ObservationIgnored let camera = FeetCamera()
    @ObservationIgnored weak var feetView: FeetView?
    @ObservationIgnored private let show: Show
    @ObservationIgnored private let player = Player.shared
    @ObservationIgnored private var music: Analysis?
    @ObservationIgnored private var round: Round?
    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private var down = [0, 0]  // fingers on each side
    @ObservationIgnored private var lift: [Float] = [0, 0]
    @ObservationIgnored private var serial = 0
    @ObservationIgnored private var drops: [Double] = []
    @ObservationIgnored private var fevers = 0
    @ObservationIgnored private var holds = 0
    @ObservationIgnored private var lates: [Double] = []
    @ObservationIgnored private var until = 0.0  // host time the countdown ends
    @ObservationIgnored private var resumeAt: Double?
    @ObservationIgnored private var lastBuzz = 0.0
    @ObservationIgnored private var checkedAt: Double?
    @ObservationIgnored private var closed = false
    /// For the tests in the simulator: plays by itself.
    @ObservationIgnored var robot: Double?

    private var usesFeet: Bool { plan.input == .feet }

    init(_ plan: Plan, show: Show) {
        self.plan = plan
        self.show = show
        let s = Profile.shared.save.settings
        timing = Timing(plan.input == .feet ? s.cameraOffset : s.fingerOffset)
        player.ended = { [weak self] in self?.finish() }
        player.interrupted = { [weak self] in self?.pause() }
    }

    // MARK: - Getting ready

    func prepare() async {
        do {
            let song = plan.song
            let music = try await Library.shared.analysis(of: song)
            let chart = await Task.detached(priority: .userInitiated) { [plan] in Choreographer.chart(for: music, level: plan.level, seed: song.id) }.value
            guard !chart.notes.isEmpty else { throw Analysis.Problem.noBeat }
            self.music = music
            let round = Round(chart: chart, rules: .init(level: plan.level, camera: usesFeet, canFail: plan.canFail, windows: plan.windows))
            round.report = { [weak self] in self?.react($0) }
            self.round = round
            // The moments where the song opens up.
            drops = zip(music.parts, music.parts.dropFirst()).compactMap { before, part in
                part.mood == .peak && before.mood != .peak ? music.beats[min(music.beats.count - 1, max(0, music.first + 4 * part.bar))] : nil
            }
            try player.load(song.url, volume: song.volume)
            player.start()
            Haptics.prepare()
            if closed { return }
            show.world = song.world
            show.begin(.play)
            if usesFeet, robot == nil { try await openCamera() } else { countdown(from: 0) }
        } catch { if !closed { problem = error.localizedDescription } }
    }
    func openCamera() async throws {
        let s = Profile.shared.save.settings
        problem = nil
        try await camera.start(s.side, wide: s.wide, sensitivity: s.sensitivity)
        if closed {
            camera.stop()
            return
        }
        checked = [false, false]
        checkedAt = nil
        phase = .check
    }
    /// Starts the camera again with other settings.
    func reopen() {
        Task {
            do { try await openCamera() } catch { problem = error.localizedDescription }
        }
    }
    func begin() {
        guard phase == .check else { return }
        countdown(from: resumeAt ?? 0)
    }

    private func countdown(from time: Double) {
        resumeAt = time
        phase = .counting
        until = Player.now() + 3
        count = nil
    }

    // MARK: - Every frame

    /// Moves the game on and says what to draw.
    func tick(_ host: Double) -> Show.Now {
        var now = Show.Now()
        now.speed = 36 / plan.level.travel
        now.travel = plan.level.travel
        guard let round, let music else {
            now.dark = 0.4
            return now
        }
        if usesFeet { readCamera(host) }
        switch phase {
        case .counting:
            let left = until - host, n = max(1, Int(left.rounded(.up)))
            if left <= 0 {
                count = nil
                phase = .playing
                player.play(from: resumeAt ?? 0, lead: (resumeAt ?? 0) > 0 ? 0 : max(0, 1.4 - (round.chart.notes.first?.time ?? 2)), rate: Float(plan.rate))
                player.effect(.go)
                resumeAt = nil
            } else if count != n {
                count = n
                player.effect(.count)
                Haptics.select()
            }
        case .playing: play(host, round, music)
        default: break
        }

        let time = phase == .playing ? player.heard(at: host) + 0.010 : (resumeAt ?? player.heard()) - (phase == .counting ? 0 : 0)
        now.time = time
        now.beat = music.beat(at: max(-8, time))
        if phase == .playing { (now.bass, now.treble) = music.level(at: time) } else { (now.bass, now.treble) = (0.25, 0.2) }
        now.calm = [.calm, .intro].contains(music.mood(at: time))
        let start = round.tiles.firstIndex { $0.note.end > time - 1.2 } ?? round.tiles.count
        now.tiles = round.tiles[start...]
        now.zones = round.chart.zones
        now.fever = isFever
        now.down = usesFeet ? [false, false] : down.map { $0 > 0 }
        now.lift = lift
        now.dark = phase == .paused ? 0.55 : phase == .over && failed ? 0.5 : 0
        return now
    }

    private func play(_ host: Double, _ round: Round, _ music: Analysis) {
        player.settle()
        let time = player.heard(at: host)
        if robot != nil { autoplay(time, round) }
        round.update(time - (usesFeet ? 0 : timing.offset), down: down.map { $0 > 0 }, grace: usesFeet && robot == nil ? 0.12 : 0)
        if usesFeet { camera.expectBoth(round.wantsBoth(at: time - timing.offset)) }
        if let drop = drops.first, time >= drop {
            drops.removeFirst()
            if time < drop + 0.3 {
                show.drop()
                player.effect(.drop, volume: 0.5)
                Haptics.thump()
            }
        }
        for t in round.tiles where t.active {
            show.sustain(t.note.foot)
            if host - lastBuzz > 0.09 {
                lastBuzz = host
                Haptics.holding()
            }
        }
        // Only tell the screen what changed.
        if score != round.score { score = round.score }
        if combo != round.combo { combo = round.combo }
        if multiplier != round.multiplier { multiplier = round.multiplier }
        let fill = isFever ? max(0, (round.feverUntil - time) / 10) : round.charge
        if abs(charge - fill) > 0.004 { charge = fill }
        if abs(energy - round.energy) > 0.004 { energy = round.energy }
        let part = min(1, max(0, time / max(1, player.duration)))
        if abs(part - progress) > 0.002 { progress = part }
    }

    private func readCamera(_ host: Double) {
        let readings = camera.take()
        guard let last = readings.last else {
            lift = lift.map { $0 * 0.8 }
            return
        }
        for r in readings where r.result.ready {
            for (i, foot) in r.result.feet.enumerated() where foot.started && foot.fresh { feetView?.step(i) }
            if phase == .playing, let round {
                round.track(r.result.feet, heard: { [player] in player.heard(at: $0 / 1000) }, timing: timing)
            } else if phase == .check {
                for (i, foot) in r.result.feet.enumerated() where foot.started && foot.fresh && foot.level > 2 * r.result.feet[1 - i].level && !checked[i] {
                    checked[i] = true
                    player.effect(.perfect)
                    Haptics.hit(.perfect)
                    show.step(Foot(rawValue: i)!)
                    if checked == [true, true] { checkedAt = host }
                }
            }
        }
        if phase == .check, let at = checkedAt, host > at + 0.9 {
            checkedAt = nil
            begin()
        }
        lift = last.result.feet.map { $0.moving ? Float(min(1, 0.35 + $0.level / 14)) : 0 }
        if dark != last.result.dark { dark = last.result.dark }
        if shaky != last.result.shaky { shaky = last.result.shaky }
        feetView?.update(last)
    }

    // MARK: - Fingers

    func touch(_ foot: Foot, at host: Double) {
        down[foot.rawValue] += 1
        guard phase == .playing, !usesFeet, let round else { return }
        let time = player.heard(at: host)
        if !round.press(foot, at: time - timing.offset) { show.step(foot) }
    }
    func release(_ foot: Foot) { down[foot.rawValue] = max(0, down[foot.rawValue] - 1) }

    // MARK: - What happened

    private func say(_ foot: Foot, _ title: String, _ j: Judgement?, hint: String? = nil) {
        serial += 1
        verdict = Verdict(id: serial, foot: foot, title: title, hint: hint, judgement: j)
    }
    private func announce(_ kind: Banner.Kind, _ title: String, _ text: String? = nil) {
        serial += 1
        banner = Banner(id: serial, kind: kind, title: title, text: text)
        let mine = serial
        Task {
            try? await Task.sleep(for: .seconds(1.7))
            if banner?.id == mine { banner = nil }
        }
    }
    private func react(_ event: Round.Event) {
        switch event {
        case .hit(let foot, let j, let late, _, let pair):
            show.hit(foot, j, pair: pair)
            player.effect(j == .perfect ? .perfect : j == .great ? .great : .good, volume: 0.55)
            Haptics.hit(j)
            say(foot, j.title, j, hint: j == .good ? (late > 0.02 ? "LATE" : late < -0.02 ? "EARLY" : nil) : nil)
            feetView?.hit(foot.rawValue, j)
            if late != 0 { lates.append(late) }
        case .held(let foot):
            holds += 1
            player.effect(.held, volume: 0.6)
            say(foot, "HELD", .perfect)
        case .letGo(let foot): say(foot, "LET GO", nil)
        case .miss(let foot):
            show.miss(foot)
            say(foot, "MISS", .miss)
        case .stray(let foot, let wrong): if wrong { say(foot, "OTHER FOOT", nil) }
        case .fever(let on):
            isFever = on
            if on {
                fevers += 1
                show.startFever()
                player.effect(.fever, volume: 0.7)
                Haptics.success()
                announce(.fever, "FEVER", "Double points")
            }
        case .zone(let kind, _, _):
            player.effect(kind == .freeze ? .freeze : .shuffle, volume: 0.7)
            if kind == .freeze { announce(.freeze, "FREEZE", "Don't move") } else { announce(.shuffle, "SHUFFLE", "Step as fast as you can") }
        case .froze:
            show.confetti(30)
            player.effect(.star, volume: 0.6)
            announce(.good, "ICE COLD", "+250")
        case .moved: announce(.bad, "YOU MOVED")
        case .shuffle(let n):
            show.step(n % 2 == 0 ? .left : .right)
            player.effect(.good, volume: 0.35)
            if let z = round?.zone, let goal = round?.shuffleGoal(z) {
                serial += 1
                banner = Banner(id: serial, kind: .shuffle, title: "\(n)", text: n < goal ? "of \(goal) steps" : "Keep going")
            }
        case .shuffled(let good):
            if good {
                show.confetti(40)
                player.effect(.star, volume: 0.6)
                announce(.good, "FAST FEET", "+250")
            } else { banner = nil }
        case .failed:
            failed = true
            phase = .over
            player.slowDown()
            player.effect(.lose, volume: 0.8)
            Haptics.failure()
            camera.stop()
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                close(passed: false)
            }
        }
    }

    // MARK: - Pausing and ending

    func pause() {
        guard phase == .playing || phase == .counting else { return }
        if phase == .playing {
            resumeAt = max(0, player.heard() - 1.2)
            player.pause()
        }
        count = nil
        phase = .paused
        down = [0, 0]
    }
    func resume() {
        guard phase == .paused else { return }
        countdown(from: resumeAt ?? 0)
    }
    private func finish() {
        guard phase == .playing else { return }
        phase = .over
        camera.stop()
        player.effect(.win, volume: 0.8)
        Haptics.success()
        show.confetti(160)
        show.fireworks(at: [-3, 7, -14], show.world.look.left)
        show.fireworks(at: [3, 8, -16], show.world.look.right)
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            close(passed: true)
        }
    }
    private func close(passed: Bool) {
        guard !closed, let round else { return }
        closed = true
        if robot == nil {
            if usesFeet { Profile.shared.save.settings.cameraOffset = timing.offset }
        }
        outcome = Outcome(
            plan: plan, passed: passed, score: round.score, stars: round.stars, accuracy: round.accuracy, combo: round.longest, counts: round.counts, steps: max(round.steps, round.counts[0] + round.counts[1] + round.counts[2]),
            fevers: fevers, zones: round.bonuses, holds: holds, full: round.fullCombo, seconds: player.heard(), late: lates.isEmpty ? 0 : lates.reduce(0, +) / Double(lates.count))
    }
    /// Leaves without a result.
    func quit() {
        closed = true
        phase = .over
        player.stop()
        camera.stop()
    }

    // MARK: - The robot

    private func autoplay(_ time: Double, _ round: Round) {
        for t in round.tiles {
            if t.note.time > time + 0.3 { break }
            if !t.done, !t.active, time >= t.note.time + 0.004 {
                down[t.note.foot.rawValue] = t.note.isHold ? 1 : 0
                round.press(t.note.foot, at: t.note.time + 0.02 * sin(t.note.time * 7))
            }
            if t.active, time > t.note.end - 0.06 { down[t.note.foot.rawValue] = 0 }
        }
        if let z = round.zone, z.kind == .shuffle, Int(time * 8) != Int(lastRobot * 8) { round.press(Int(time * 8) % 2 == 0 ? .left : .right, at: time) }
        lastRobot = time
    }
    @ObservationIgnored private var lastRobot = 0.0
}
