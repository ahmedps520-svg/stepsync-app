import Foundation

/// A pair of shoes, and what it takes to get it. Its pictures are
/// `Prints/shoe-….png` and `Prints/sole-….png`.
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
}

enum Shoes {
    static let all: [Sneaker] = [
        Sneaker(id: "first", title: "First Step", key: .free),
        Sneaker(id: "night", title: "Night Shift", key: .free),
        Sneaker(id: "court", title: "Red Court", key: .level(3)),
        Sneaker(id: "mint", title: "Fresh Mint", key: .level(6)),
        Sneaker(id: "circuit", title: "Circuit", key: .stars(25)),
        Sneaker(id: "sunrise", title: "Sunrise", key: .level(10)),
        Sneaker(id: "ocean", title: "Deep Water", key: .streak(3)),
        Sneaker(id: "magma", title: "Magma", key: .stars(60)),
        Sneaker(id: "royal", title: "Royal", key: .level(16)),
        Sneaker(id: "ghost", title: "Ghost", key: .streak(7)),
        Sneaker(id: "gold", title: "Solid Gold", key: .pro),
        Sneaker(id: "prism", title: "Prism", key: .pro),
        Sneaker(id: "legend", title: "Barefoot", key: .stars(120)),
    ]
    static func named(_ id: String) -> Sneaker { all.first { $0.id == id } ?? all[0] }
    static func index(_ id: String) -> Int { all.firstIndex { $0.id == id } ?? 0 }
}
