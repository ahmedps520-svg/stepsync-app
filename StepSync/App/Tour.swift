import Foundation

/// A stop on the tour through the worlds.
struct Stage: Identifiable, Equatable, Hashable {
    enum Twist: String {
        case none, fast, sharp, boss
        var title: String {
            switch self {
            case .none: ""
            case .fast: "High speed"
            case .sharp: "Sharp timing"
            case .boss: "Boss"
            }
        }
        var text: String {
            switch self {
            case .none: ""
            case .fast: "The song runs faster than usual."
            case .sharp: "Steps have to be closer to the beat."
            case .boss: "Misses drain your energy. Keep it above zero until the end."
            }
        }
        var symbol: String {
            switch self {
            case .none: "music.note"
            case .fast: "hare.fill"
            case .sharp: "scope"
            case .boss: "crown.fill"
            }
        }
    }
    var world: World
    var number: Int  // in this world, from 0
    var song: String
    var level: Level
    var twist: Twist
    var id: String { "\(world.rawValue)-\(number)" }
}

@MainActor
enum Tour {
    static let worlds: [World] = [.city, .sunset, .ice, .sky, .desert, .orbit, .lava, .stage]
    static let free = 2  // worlds without Pro

    static func stages(_ world: World) -> [Stage] {
        let songs = Library.shared.songs(in: world), place = worlds.firstIndex(of: world)!
        return songs.enumerated().map { i, song in
            let last = i == songs.count - 1
            // It gets harder within a world and from world to world.
            let hardness = Double(place) * 0.36 + Double(i) / Double(max(1, songs.count - 1)) * 0.9
            let level = Level.allCases[min(3, Int(hardness))]
            let twist: Stage.Twist = last ? .boss : place == 0 ? .none : i == 2 ? .fast : i == 4 ? .sharp : .none
            return Stage(world: world, number: i, song: song.id, level: level, twist: twist)
        }
    }
    static func stars(_ world: World, _ save: Save) -> Int { stages(world).reduce(0) { $0 + (save.tour[$1.id] ?? 0) } }
    /// A world opens with half of the stars of the one before.
    static func needed(_ world: World) -> Int {
        let i = worlds.firstIndex(of: world)!
        return i == 0 ? 0 : stages(worlds[i - 1]).count * 3 / 2
    }
    static func isOpen(_ world: World, _ save: Save) -> Bool {
        let i = worlds.firstIndex(of: world)!
        return i == 0 || stars(worlds[i - 1], save) >= needed(world)
    }
    static func isOpen(_ stage: Stage, _ save: Save) -> Bool {
        guard isOpen(stage.world, save) else { return false }
        return stage.number == 0 || (save.tour["\(stage.world.rawValue)-\(stage.number - 1)"] ?? 0) > 0
    }
    /// Where the player goes on.
    static func next(_ save: Save) -> Stage? {
        for w in worlds where isOpen(w, save) {
            if let s = stages(w).first(where: { isOpen($0, save) && save.tour[$0.id] ?? 0 == 0 }) { return s }
        }
        return worlds.flatMap { isOpen($0, save) ? stages($0) : [] }.min { (save.tour[$0.id] ?? 0) < (save.tour[$1.id] ?? 0) }
    }
}
