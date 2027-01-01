import Foundation
import Observation

/// Everything the game remembers about the player. It stays on the phone.
struct Save: Codable {
    struct Best: Codable {
        var score = 0
        var stars = 0
        var accuracy = 0.0
        var combo = 0
        var full = false
    }
    struct Settings: Codable {
        enum Input: String, Codable { case feet, fingers }
        var input = Input.feet
        var side = FeetCamera.Side.rear
        var wide = false
        var sensitivity = Motion.Sensitivity.normal
        var vibration = true
        var effects = 0.8
        var calm = false  // less movement in the picture
        var cameraOffset = 0.0  // learned while playing
        var fingerOffset = 0.0
        var level = Level.easy
    }
    var xp = 0
    var best: [String: Best] = [:]  // by song and level
    var tour: [String: Int] = [:]  // stars by stage
    var streak = 0
    var longest = 0
    var lastDay = ""
    var freezeDay = ""  // the day the daily was done
    var sneaker = "first"
    var settings = Settings()
    var welcomed = false
    var learned = false  // the first round is over
    var usedFront = false

    // Totals
    var steps = 0
    var perfects = 0
    var songs = 0
    var seconds = 0.0
    var fevers = 0
    var zones = 0
    var combo = 0

    // Today
    var day = ""
    var playsToday = 0
    var daily: Int?  // the score of the daily challenge
    var missions: [String: Double] = [:]
    var claimed: [String] = []
}

struct Mission: Identifiable, Equatable {
    enum Goal: String { case perfects, songs, combo, fevers, zones, own, stars, holds, worlds }
    var goal: Goal
    var amount: Int
    var xp: Int
    var id: String { goal.rawValue }
    var title: String {
        switch goal {
        case .perfects: "Land \(amount) perfect steps"
        case .songs: "Finish \(amount) songs"
        case .combo: "Reach a combo of \(amount)"
        case .fevers: "Light up Fever \(amount) times"
        case .zones: "Clear \(amount) Freeze or Shuffle zones"
        case .own: "Play a song of your own"
        case .stars: "Earn \(amount) stars"
        case .holds: "Hold \(amount) long tiles to the end"
        case .worlds: "Play in \(amount) different worlds"
        }
    }
    var symbol: String {
        switch goal {
        case .perfects: "sparkles"
        case .songs: "music.note.list"
        case .combo: "flame.fill"
        case .fevers: "bolt.fill"
        case .zones: "snowflake"
        case .own: "square.and.arrow.down.fill"
        case .stars: "star.fill"
        case .holds: "arrow.down.to.line"
        case .worlds: "globe"
        }
    }
    static let all: [Mission] = [
        Mission(goal: .perfects, amount: 120, xp: 150), Mission(goal: .songs, amount: 3, xp: 150), Mission(goal: .combo, amount: 50, xp: 200), Mission(goal: .fevers, amount: 4, xp: 150),
        Mission(goal: .zones, amount: 4, xp: 200), Mission(goal: .own, amount: 1, xp: 150), Mission(goal: .stars, amount: 6, xp: 200), Mission(goal: .holds, amount: 15, xp: 150), Mission(goal: .worlds, amount: 3, xp: 200),
    ]
}

@MainActor @Observable
final class Profile {
    static let shared = Profile()
    static let freeSongs = 5
    static let freeOwn = 2
    var save: Save
    @ObservationIgnored private let file = URL.applicationSupportDirectory.appending(path: "player.json")

    private init() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        save = (try? JSONDecoder().decode(Save.self, from: Data(contentsOf: file))) ?? Save()
        newDay()
    }
    func store() { try? JSONEncoder().encode(save).write(to: file, options: .atomic) }

    // MARK: - Days

    static func name(_ date: Date = .now) -> String { date.formatted(.iso8601.year().month().day().dateSeparator(.dash)) }
    private var localDay: String {
        let p = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }
    func newDay() {
        let today = localDay
        guard save.day != today else { return }
        save.day = today
        save.playsToday = 0
        save.daily = nil
        save.missions = [:]
        save.claimed = []
        store()
    }
    private func yesterday() -> String {
        let p = Calendar.current.dateComponents([.year, .month, .day], from: Calendar.current.date(byAdding: .day, value: -1, to: .now)!)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }
    /// The streak as it is today, which is over after a day without a song.
    var streak: Int { save.lastDay == localDay || save.lastDay == yesterday() ? save.streak : 0 }
    var playedToday: Bool { save.lastDay == localDay }
    var missions: [Mission] {
        var dice = Dice("missions " + save.day), pool = Mission.all
        return (0..<3).map { _ in pool.remove(at: dice.pick(pool.count)) }
    }

    // MARK: - Levels

    nonisolated static func needed(for level: Int) -> Int { level <= 1 ? 0 : Int(260 * pow(Double(level - 1), 1.42) / 10) * 10 }
    nonisolated static func level(_ xp: Int) -> Int {
        var n = 1
        while xp >= needed(for: n + 1) { n += 1 }
        return n
    }
    var level: Int { Self.level(save.xp) }
    var progress: Double {
        let a = Self.needed(for: level), b = Self.needed(for: level + 1)
        return Double(save.xp - a) / Double(b - a)
    }
    var stars: Int { save.tour.values.reduce(0, +) + save.best.values.reduce(0) { $0 + $1.stars } }

    func best(_ song: Song, _ level: Level) -> Save.Best? { save.best["\(song.id)/\(level.rawValue)"] }
    func stars(_ song: Song) -> Int { Level.allCases.compactMap { best(song, $0)?.stars }.max() ?? 0 }

    func owns(_ s: Sneaker, pro: Bool) -> Bool {
        switch s.key {
        case .free: true
        case .level(let n): level >= n
        case .stars(let n): stars >= n
        case .streak(let n): save.longest >= n
        case .pro: pro
        }
    }
    var sneaker: Sneaker { Skins.named(save.sneaker) }

    // MARK: - After a song

    struct Gain: Equatable {
        var xp = 0
        var from = 0
        var record = false
        var unlocked: [String] = []
        var missions: [String] = []
        var streak: Int?
    }
    func finish(_ r: Outcome) -> Gain {
        newDay()
        let before = Set(Skins.all.filter { owns($0, pro: false) }.map(\.id))
        var gain = Gain(from: save.xp)
        save.steps += r.steps
        save.perfects += r.counts[0]
        save.songs += 1
        save.seconds += r.seconds
        save.fevers += r.fevers
        save.zones += r.zones
        save.combo = max(save.combo, r.combo)
        save.learned = true
        if save.lastDay != localDay {
            save.streak = streak + 1
            save.longest = max(save.longest, save.streak)
            save.lastDay = localDay
            gain.streak = save.streak
        }
        if r.passed {
            let key = "\(r.plan.song.id)/\(r.plan.level.rawValue)"
            var b = save.best[key] ?? Save.Best()
            gain.record = r.score > b.score
            b.score = max(b.score, r.score)
            b.stars = max(b.stars, r.stars)
            b.accuracy = max(b.accuracy, r.accuracy)
            b.combo = max(b.combo, r.combo)
            b.full = b.full || r.full
            save.best[key] = b
            if let stage = r.plan.stage { save.tour[stage.id] = max(save.tour[stage.id] ?? 0, r.stars) }
            if r.plan.daily { save.daily = max(save.daily ?? 0, r.score) }
        }
        gain.xp = (r.passed ? 40 : 15) + Int(Double(r.score) / 220) + r.stars * 20 + (r.full ? 60 : 0) + (r.plan.daily ? 60 : 0)

        func add(_ g: Mission.Goal, _ n: Int, most: Bool = false) { save.missions[g.rawValue] = most ? max(save.missions[g.rawValue] ?? 0, Double(n)) : (save.missions[g.rawValue] ?? 0) + Double(n) }
        add(.perfects, r.counts[0])
        add(.songs, r.passed ? 1 : 0)
        add(.combo, r.combo, most: true)
        add(.fevers, r.fevers)
        add(.zones, r.zones)
        add(.own, r.plan.song.origin == .own ? 1 : 0)
        add(.stars, r.stars)
        add(.holds, r.holds)
        if save.missions["world " + r.plan.song.world.rawValue] == nil {
            save.missions["world " + r.plan.song.world.rawValue] = 1
            add(.worlds, 1)
        }
        for m in missions where (save.missions[m.id] ?? 0) >= Double(m.amount) && !save.claimed.contains(m.id) {
            save.claimed.append(m.id)
            gain.missions.append(m.title)
            gain.xp += m.xp
        }
        save.xp += gain.xp
        gain.unlocked = Skins.all.filter { !before.contains($0.id) && owns($0, pro: false) }.map(\.id)
        store()
        return gain
    }
    func done(_ m: Mission) -> Int { min(m.amount, Int(save.missions[m.id] ?? 0)) }
}
