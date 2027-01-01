import Foundation

typealias Color3 = SIMD3<Float>

extension SIMD3 where Scalar == Float {
    init(hex: Int) { self.init(Float(hex >> 16 & 255) / 255, Float(hex >> 8 & 255) / 255, Float(hex & 255) / 255) }
}

/// The floors of the game. Each has its own paper and its own two inks. The
/// left foot is always the warm ink, the right foot the cool one. The order is
/// the one the shader uses for the patterns.
enum World: String, Codable, CaseIterable, Identifiable {
    case city, sunset, ice, sky, desert, orbit, lava, stage
    var id: String { rawValue }
    var index: Int { World.allCases.firstIndex(of: self)! }
    var title: String {
        switch self {
        case .city: "Crosswalk"
        case .sunset: "Boardwalk"
        case .ice: "Ice Rink"
        case .sky: "Meadow"
        case .desert: "Desert"
        case .orbit: "Moon"
        case .lava: "Volcano"
        case .stage: "Dance Floor"
        }
    }

    struct Look: Equatable {
        var paper, left, right: Color3
        static let ink = Color3(hex: 0x22252b)
        func color(_ foot: Foot) -> Color3 { foot == .left ? left : right }
    }
    var look: Look {
        switch self {
        case .city: Look(paper: .init(hex: 0xe6e8ec), left: .init(hex: 0xdd7055), right: .init(hex: 0x4b73a8))
        case .sunset: Look(paper: .init(hex: 0xf4e2db), left: .init(hex: 0xe0654f), right: .init(hex: 0x3f8390))
        case .ice: Look(paper: .init(hex: 0xdce8ee), left: .init(hex: 0xdc7a6c), right: .init(hex: 0x3d6cb0))
        case .sky: Look(paper: .init(hex: 0xdfe9d6), left: .init(hex: 0xdc7a3e), right: .init(hex: 0x3c7c8c))
        case .desert: Look(paper: .init(hex: 0xeddfc4), left: .init(hex: 0xc9583d), right: .init(hex: 0x41717d))
        case .orbit: Look(paper: .init(hex: 0xdbdde0), left: .init(hex: 0xd86a58), right: .init(hex: 0x54659c))
        case .lava: Look(paper: .init(hex: 0xe9dad4), left: .init(hex: 0xcc4b36), right: .init(hex: 0x4d6178))
        case .stage: Look(paper: .init(hex: 0xf0e6c8), left: .init(hex: 0xdd6238), right: .init(hex: 0x2f7296))
        }
    }
}
