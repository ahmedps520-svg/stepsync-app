import Foundation

enum Foot: Int, Codable, CaseIterable {
    case left, right
    var other: Foot { self == .left ? .right : .left }
}

enum Level: String, Codable, CaseIterable, Identifiable {
    case easy, normal, hard, expert
    var id: String { rawValue }
    var title: String {
        switch self {
        case .easy: "Chill"
        case .normal: "Groove"
        case .hard: "Hyped"
        case .expert: "Insane"
        }
    }
    /// How far off the beat a step may be, in seconds.
    var window: Double { [0.225, 0.170, 0.132, 0.108][index] }
    var great: Double { [0.150, 0.115, 0.090, 0.072][index] }
    var perfect: Double { [0.085, 0.062, 0.048, 0.038][index] }
    /// How long a tile is on its way, in seconds.
    var travel: Double { [2.5, 2.1, 1.8, 1.55][index] }
    var index: Int { Level.allCases.firstIndex(of: self)! }
}

/// One tile. A `pair` has a twin for the other foot at the same time.
struct Note: Codable, Equatable {
    var time: Double
    var foot: Foot
    var length = 0.0
    var pair = false
    var end: Double { time + length }
    var isHold: Bool { length > 0 }
}

/// A stretch across the whole road.
struct Zone: Codable, Equatable {
    enum Kind: String, Codable {
        case freeze  // stand still
        case shuffle  // step as fast as you can
    }
    var kind: Kind
    var from: Double
    var to: Double
}

enum Mood: String, Codable { case intro, calm, verse, build, peak, end }

/// A few bars of music that belong together.
struct Phrase {
    var from: Double
    var to: Double
    var mood: Mood
    var moments: [Moment]
    var last = false
}

/// A moment in the music that could get a step.
struct Moment: Codable, Equatable {
    /// Where in the bar it is.
    enum Place: Int, Codable { case sixteenth = -1, eighth, beat, bar }
    var time: Double
    var strength: Double  // 0...9
    var place: Place
}

struct Chart: Codable, Equatable {
    var notes: [Note]
    var zones: [Zone]
    var length: Double
}

/// The same seed always gives the same numbers, on every device.
struct Dice {
    private var state: UInt32
    init(_ seed: String) {
        state = 2_166_136_261
        for byte in seed.utf8 { state = (state ^ UInt32(byte)) &* 16_777_619 }
    }
    mutating func roll() -> Double {
        state = state &+ 0x6d2b_79f5
        var t = (state ^ (state >> 15)) &* (state | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }
    mutating func pick(_ count: Int) -> Int { min(count - 1, Int(roll() * Double(count))) }
}
