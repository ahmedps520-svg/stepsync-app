import Foundation

/// The sneakers in the locker, and what it takes to get them.
struct Sneaker: Identifiable, Equatable {
    enum Key: Equatable {
        case free
        case level(Int)
        case stars(Int)
        case streak(Int)
        case pro
    }
    var id: String
    var title: String
    var key: Key
    var skin: Skin
}

enum Skins {
    private static func skin(_ sole: SIMD4<Float>, _ upper: SIMD4<Float>, _ cap: SIMD4<Float>, _ stripes: SIMD4<Float>, _ laces: SIMD4<Float>, _ inside: SIMD4<Float> = [0.03, 0.03, 0.04, 0]) -> Skin {
        Skin(sole: sole, upper: upper, cap: cap, stripes: stripes, laces: laces, inside: inside)
    }
    static let all: [Sneaker] = [
        Sneaker(id: "first", title: "First Step", key: .free, skin: skin([0.95, 0.95, 0.98, 0], [0.90, 0.90, 0.94, 0], [0.80, 0.82, 0.90, 0], [0.05, 0.75, 1.0, 1.1], [0.95, 0.95, 0.98, 0])),
        Sneaker(id: "night", title: "Night Shift", key: .free, skin: skin([0.9, 0.9, 0.95, 0], [0.035, 0.035, 0.05, 0], [0.02, 0.02, 0.03, 0], [1.0, 0.08, 0.45, 1.4], [0.85, 0.85, 0.9, 0])),
        Sneaker(id: "court", title: "Red Court", key: .level(3), skin: skin([0.95, 0.94, 0.90, 0], [0.90, 0.90, 0.88, 0], [0.70, 0.02, 0.03, 0], [0.02, 0.02, 0.03, 0], [0.75, 0.03, 0.04, 0])),
        Sneaker(id: "mint", title: "Fresh Mint", key: .level(6), skin: skin([0.98, 0.98, 0.98, 0], [0.30, 0.85, 0.66, 0], [0.96, 0.96, 0.94, 0], [0.98, 0.98, 0.98, 0], [0.98, 0.98, 0.98, 0])),
        Sneaker(id: "circuit", title: "Circuit", key: .stars(25), skin: skin([0.03, 1.0, 0.45, 1.0], [0.02, 0.03, 0.04, 0], [0.03, 0.05, 0.06, 0], [0.03, 1.0, 0.45, 1.6], [0.03, 0.9, 0.4, 0.6])),
        Sneaker(id: "sunrise", title: "Sunrise", key: .level(10), skin: skin([1.0, 0.72, 0.15, 0.3], [1.0, 0.28, 0.12, 0], [0.55, 0.06, 0.38, 0], [1.0, 0.85, 0.2, 0.9], [1.0, 0.95, 0.85, 0])),
        Sneaker(id: "ocean", title: "Deep Water", key: .streak(3), skin: skin([0.55, 0.90, 1.0, 0.2], [0.02, 0.16, 0.50, 0], [0.01, 0.06, 0.25, 0], [0.10, 0.80, 1.0, 1.2], [0.75, 0.95, 1.0, 0])),
        Sneaker(id: "magma", title: "Magma", key: .stars(60), skin: skin([1.0, 0.25, 0.02, 1.6], [0.05, 0.035, 0.04, 0], [0.03, 0.02, 0.025, 0], [1.0, 0.45, 0.04, 1.9], [0.12, 0.08, 0.08, 0])),
        Sneaker(id: "royal", title: "Royal", key: .level(16), skin: skin([0.95, 0.70, 0.22, 0], [0.16, 0.03, 0.34, 0], [0.10, 0.015, 0.22, 0], [1.0, 0.72, 0.22, 0.5], [1.0, 0.78, 0.30, 0])),
        Sneaker(id: "ghost", title: "Ghost", key: .streak(7), skin: skin([0.65, 0.85, 1.0, 0.9], [0.75, 0.88, 1.0, 0.25], [0.60, 0.78, 1.0, 0.25], [0.9, 0.97, 1.0, 1.2], [0.9, 0.97, 1.0, 0.4], [0.3, 0.5, 0.8, 0.8])),
        Sneaker(id: "gold", title: "Solid Gold", key: .pro, skin: skin([1.0, 0.74, 0.26, 0.08], [1.0, 0.62, 0.16, 0.06], [0.95, 0.52, 0.10, 0.05], [1.0, 0.9, 0.6, 0.6], [1.0, 0.85, 0.5, 0.1])),
        Sneaker(id: "prism", title: "Prism", key: .pro, skin: skin([0.25, 0.95, 1.0, 0.9], [0.62, 0.20, 1.0, 0.15], [1.0, 0.20, 0.60, 0.25], [1.0, 0.95, 0.25, 1.3], [0.98, 0.98, 1.0, 0.2])),
        Sneaker(id: "legend", title: "Legend", key: .stars(120), skin: skin([1.0, 1.0, 1.0, 1.1], [0.012, 0.012, 0.018, 0], [0.012, 0.012, 0.018, 0], [1.0, 1.0, 1.0, 1.8], [1.0, 1.0, 1.0, 0.8])),
    ]
    static func named(_ id: String) -> Sneaker { all.first { $0.id == id } ?? all[0] }
}
