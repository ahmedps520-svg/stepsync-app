import CoreVideo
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
    /// What mistakes cost, compared to other songs.
    var toll: Double { stage?.twist == .boss ? 1.25 : first ? 0.5 : 1 }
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
    /// How much of the song was played, from 0 to 1.
    var reached: Double
    /// Seconds the steps were late on average, early ones are negative.
    var late: Double

    /// The share of the steps that were hit at all.
    private var share: Double { Double(counts[0] + counts[1] + counts[2]) / Double(max(1, counts.reduce(0, +))) }
    var isGood: Bool { passed && share > 0.8 }
    /// The letter on the results.
    var rank: String {
        if !passed { return "D" }
        let clean = Double(counts[0]) / Double(max(1, counts[0] + counts[1] + counts[2]))
        return share > 0.97 && clean > 0.55 ? "S" : share > 0.92 ? "A" : share > 0.8 ? "B" : share > 0.6 ? "C" : "D"
    }
}

/// One game, from the camera check to the last tile.
@MainActor @Observable
final class Game {
    enum Phase: Equatable { case loading, check, counting, playing, paused, over, lost }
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
    private(set) var energy = 1.0
    private(set) var progress = 0.0
    /// How loud the song is from start to end, as bars of 1 to 8.
    private(set) var wave: [Int] = []
    private(set) var verdict: Verdict?
    private(set) var banner: Banner?
    private(set) var count: Int?
    private(set) var failed = false
    /// How a lost song can go on, and the seconds to decide.
    private(set) var offer: Store.Offer?
    private(set) var left = 0
    private(set) var buying = false
    /// Apple takes long to answer. Nobody should be stuck here because of that.
    private(set) var slow = false
    private(set) var notice: String?
    /// Which feet showed a step in the check before the song.
    private(set) var checked = [false, false]
    /// How many steps of each foot the camera saw in the check.
    private(set) var seen = [0, 0]
    @ObservationIgnored private var starting = [false, false]
    private(set) var dark = false
    private(set) var shaky = false
    private(set) var outcome: Outcome?

    @ObservationIgnored let camera = FeetCamera()
    /// The newest picture of the camera, ready to be drawn.
    @ObservationIgnored private(set) var picture: Picture?
    @ObservationIgnored private var film: Film?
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
    @ObservationIgnored private var lostAt = 0.0
    @ObservationIgnored private var lastBeat = 0
    @ObservationIgnored private var lastBuzz = 0.0
    @ObservationIgnored private var checkedAt: Double?
    @ObservationIgnored private var closed = false
    /// For the tests in the simulator: plays by itself.
    @ObservationIgnored var robot: Double?
    /// From this second on it only makes mistakes.
    @ObservationIgnored var gives = Double.infinity
    /// For the tests in the simulator: the drawn feet step by themselves.
    @ObservationIgnored var dances: String?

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
            let round = Round(chart: chart, rules: .init(level: plan.level, camera: usesFeet, windows: plan.windows, toll: plan.toll))
            round.report = { [weak self] in self?.react($0) }
            self.round = round
            wave = Self.wave(of: music)
            // The moments where the song opens up.
            drops = zip(music.parts, music.parts.dropFirst()).compactMap { before, part in
                part.mood == .peak && before.mood != .peak ? music.beats[min(music.beats.count - 1, max(0, music.first + 4 * part.bar))] : nil
            }
            try player.load(song.url, volume: song.volume)
            player.start()
            Haptics.prepare()
            if closed { return }
            show.begin()
            if usesFeet, robot == nil { try await openCamera() } else { countdown(from: 0) }
        } catch { if !closed { problem = error.localizedDescription } }
    }
    private static func wave(of music: Analysis) -> [Int] {
        var loud = [Float](repeating: 0, count: 44)
        for i in 0..<44 * 12 {
            let (bass, treble) = music.level(at: music.duration * Double(i) / Double(44 * 12))
            loud[i / 12] += bass + treble
        }
        let top = max(0.01, loud.max() ?? 1)
        return loud.map { max(1, Int((8 * pow($0 / top, 1.6)).rounded())) }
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
        seen = [0, 0]
        starting = [false, false]
        checkedAt = nil
        phase = .check
        show.shot = .check
        #if targetEnvironment(simulator)
        if let dances { camera.follow(Dance(steps: dances == "check" ? [(3, 0)] : (0..<20).map { (3 + 1.1 * Double($0), $0 % 2) }, shift: Player.now())) }
        #endif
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
        show.shot = .play
        until = Player.now() + 3
        count = nil
    }

    // MARK: - Every frame

    /// Moves the game on and says what to draw.
    func tick(_ host: Double) -> Show.Now {
        var now = Show.Now()
        now.travel = plan.level.travel
        guard let round, let music else { return now }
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

        let time = phase == .playing ? player.heard(at: host) + 0.010 : resumeAt ?? player.heard()
        now.time = time
        now.beat = music.beat(at: max(-8, time))
        now.moving = phase == .playing
        now.mood = time > 0 ? music.mood(at: time) : .intro
        if now.moving { now.bass = music.level(at: time).0 }
        let start = round.tiles.firstIndex { $0.note.end > time - 1.2 } ?? round.tiles.count
        now.tiles = round.tiles[start...]
        now.zones = round.chart.zones
        now.fever = isFever
        now.energy = Float(round.energy)
        now.lost = failed
        if film == nil { for i in 0...1 { lift[i] += ((down[i] > 0 ? 0 : 1) - lift[i]) * (down[i] > 0 ? 0.6 : 0.15) } }
        now.lift = lift
        now.film = film
        return now
    }

    private func play(_ host: Double, _ round: Round, _ music: Analysis) {
        player.settle()
        let time = player.heard(at: host)
        if robot != nil, time < gives { autoplay(time, round) }
        round.update(time - (usesFeet ? 0 : timing.offset), down: down.map { $0 > 0 }, grace: usesFeet && robot == nil ? 0.2 : 0)
        if usesFeet { camera.expectBoth(round.wantsBoth(at: time - timing.offset)) }
        if let drop = drops.first, time >= drop {
            drops.removeFirst()
            if time < drop + 0.3 {
                show.drop()
                player.effect(.drop, volume: 0.5)
                Haptics.thump()
            }
        }
        let beat = Int(music.beat(at: time).rounded(.down))
        if beat != lastBeat {
            lastBeat = beat
            if round.energy < 0.3, !round.failed {
                player.effect(.heart, volume: 0.8)
                Haptics.beat()
            }
        }
        if host - lastBuzz > 0.09, round.tiles.contains(where: { $0.active }) {
            lastBuzz = host
            Haptics.holding()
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
        #if targetEnvironment(simulator)
        if dances != nil, phase == .playing, let round { camera.follow(Dance(round.chart, shift: host - player.heard(at: host))) }
        #endif
        if let newest = camera.picture {
            picture = newest
            var f = film ?? Film()
            f.light = newest.light
            f.ratio = Float(CVPixelBufferGetWidthOfPlane(newest.buffer, 0)) / Float(CVPixelBufferGetHeightOfPlane(newest.buffer, 0))
            if let last = readings.last {
                f.divider = Float(last.divider)
                f.focus = Float(last.focus)
                for (i, foot) in last.result.feet.enumerated() {
                    // The side that moves glows in its own color.
                    let goal = foot.moving ? Float(min(1, 0.6 + foot.level / 14, 1.3 * foot.level)) : 0
                    f.glow[i] += (goal - f.glow[i]) * (goal > f.glow[i] ? 0.5 : 0.14)
                }
            }
            film = f
        }
        guard let last = readings.last else { return }
        for r in readings where r.result.ready {
            if phase == .playing, let round {
                round.track(r.result.feet, heard: { [player] in player.heard(at: $0 / 1000) }, timing: timing)
            } else if phase == .check {
                for (i, foot) in r.result.feet.enumerated() {
                    if foot.started { starting[i] = foot.fresh }
                    if !foot.moving { starting[i] = false }
                    // Fainter than any real step is only a flicker of the picture.
                    // While playing it costs nothing, but here it would be puzzling.
                    guard starting[i], foot.level > 0.45 else { continue }
                    starting[i] = false
                    seen[i] += 1
                    show.step(Foot(rawValue: i)!, at: SIMD2<Float>(r.toes[i]))
                    guard foot.level > 2 * r.result.feet[1 - i].level, !checked[i] else { continue }
                    checked[i] = true
                    player.effect(.perfect)
                    Haptics.hit(.perfect)
                    if checked == [true, true] { checkedAt = host }
                }
            }
        }
        if phase == .check, let at = checkedAt, host > at + 0.9 {
            checkedAt = nil
            begin()
        }
        if dark != last.result.dark { dark = last.result.dark }
        if shaky != last.result.shaky { shaky = last.result.shaky }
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
        case .hit(let foot, let j, let late, _, _):
            show.hit(foot, j)
            player.effect(j == .perfect ? .perfect : j == .great ? .great : .good, volume: 0.55)
            Haptics.hit(j)
            say(foot, j.title, j, hint: j == .good ? (late > 0.02 ? "late" : late < -0.02 ? "early" : nil) : nil)
            if late != 0 { lates.append(late) }
        case .held(let foot):
            holds += 1
            player.effect(.held, volume: 0.6)
            say(foot, "Held", .perfect)
        case .letGo(let foot): say(foot, "Let go", nil)
        case .miss(let foot):
            say(foot, Judgement.miss.title, .miss)
        case .stray(let foot, let wrong): if wrong { say(foot, "Other foot", nil) }
        case .fever(let on):
            isFever = on
            if on {
                fevers += 1
                player.effect(.fever, volume: 0.7)
                Haptics.success()
                announce(.fever, "Fever", "Double points")
            }
        case .zone(let kind, _, _):
            player.effect(kind == .freeze ? .freeze : .shuffle, volume: 0.7)
            if kind == .freeze { announce(.freeze, "Freeze", "Don’t move") } else { announce(.shuffle, "Shuffle", "Step as fast as you can") }
        case .froze:
            show.scatter(10)
            player.effect(.star, volume: 0.6)
            announce(.good, "Not a move", "+250")
        case .moved: announce(.bad, "You moved")
        case .shuffle(let n):
            show.step(n % 2 == 0 ? .left : .right)
            player.effect(.good, volume: 0.35)
            if let z = round?.zone, let goal = round?.shuffleGoal(z) {
                serial += 1
                banner = Banner(id: serial, kind: .shuffle, title: "\(n)", text: n < goal ? "of \(goal) steps" : "Keep going")
            }
        case .shuffled(let good):
            if good {
                show.scatter(12)
                player.effect(.star, volume: 0.6)
                announce(.good, "Fast feet", "+250")
            } else { banner = nil }
        case .failed:
            failed = true
            energy = 0
            phase = .over
            (verdict, banner) = (nil, nil)
            lostAt = max(0, player.heard() - 1.2)
            player.slowDown()
            player.effect(.lose, volume: 0.8)
            Haptics.failure()
            Task {
                try? await Task.sleep(for: .seconds(1.9))
                propose()
            }
        }
    }

    // MARK: - After a lost song

    /// Seconds to decide whether to go on.
    private static let patience: Int = {
        #if targetEnvironment(simulator)
        // The tests need longer to find the buttons than people do.
        if ProcessInfo.processInfo.arguments.contains("-patient") { return 60 }
        #endif
        return 5
    }()
    private func propose() {
        guard !closed else { return }
        offer = Store.shared.offer()
        guard offer != nil else {
            close(passed: false)
            return
        }
        left = Self.patience
        phase = .lost
        player.effect(.count, volume: 0.6)
        Task {
            var tenths = 0
            while phase == .lost, left > 0 {
                try? await Task.sleep(for: .milliseconds(100))
                // The clock stands still while Apple asks for the payment.
                if buying || UIApplication.shared.applicationState != .active { continue }
                tenths += 1
                if tenths % 10 > 0 { continue }
                left -= 1
                if left > 0, phase == .lost { player.effect(.count, volume: 0.6) }
            }
            if phase == .lost { decline() }
        }
    }
    func decline() {
        guard phase == .lost, !buying || slow else { return }
        phase = .over
        close(passed: false)
    }
    func goOn() {
        guard phase == .lost, !buying, let offer else { return }
        notice = nil
        switch offer {
        case .free:
            Profile.shared.useContinue()
            revive()
        case .kept: if Store.shared.useContinue() { revive() }
        case .paid:
            buying = true
            let wait = Task {
                try await Task.sleep(for: .seconds(8))
                slow = true
            }
            Task {
                let paid = await Store.shared.buyContinue()
                wait.cancel()
                (buying, slow) = (false, false)
                // Without this song it stays for the next one.
                if paid, phase == .lost, Store.shared.useContinue() {
                    revive()
                    return
                }
                notice = Store.shared.problem
                Store.shared.problem = nil
                left = max(left, notice == nil ? 3 : Self.patience)
            }
        }
    }
    /// Goes on right where the song stopped, after a short countdown.
    private func revive() {
        guard let round else { return }
        round.revive()
        (failed, offer, energy, combo, down) = (false, nil, 1, 0, [0, 0])
        player.effect(.star)
        Haptics.success()
        countdown(from: lostAt)
    }

    // MARK: - Pausing and ending

    func pause() {
        guard phase == .playing || phase == .counting else { return }
        if phase == .playing {
            resumeAt = max(0, player.heard() - 1.2)
            player.pause()
            round?.rest()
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
        player.effect(.win, volume: 0.8)
        Haptics.success()
        show.scatter(26)
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            close(passed: true)
        }
    }
    private func close(passed: Bool) {
        guard !closed, let round else { return }
        closed = true
        camera.stop()
        if robot == nil {
            if usesFeet { Profile.shared.save.settings.cameraOffset = timing.offset }
        }
        outcome = Outcome(
            plan: plan, passed: passed, score: round.score, stars: round.stars, accuracy: round.accuracy, combo: round.longest, counts: round.counts, steps: max(round.steps, round.counts[0] + round.counts[1] + round.counts[2]),
            fevers: fevers, zones: round.bonuses, holds: holds, full: round.fullCombo, seconds: player.heard(), reached: min(1, player.heard() / max(1, player.duration)), late: lates.isEmpty ? 0 : lates.reduce(0, +) / Double(lates.count))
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
