import Foundation

typealias Color3 = SIMD3<Float>

extension SIMD3 where Scalar == Float {
    init(hex: Int) { self.init(Float(hex >> 16 & 255) / 255, Float(hex >> 8 & 255) / 255, Float(hex & 255) / 255) }
    init(_ text: String) { self.init(hex: Int(text.dropFirst(), radix: 16) ?? 0) }
}

/// The colors that are the same everywhere.
enum Ink {
    static let left = Color3(hex: 0xf0243f)
    static let right = Color3(hex: 0x22d3ee)
    static let white = Color3(repeating: 1)
    static func of(_ foot: Foot) -> Color3 { foot == .left ? left : right }
}

/// The folder with all pictures. Only the tool that draws without the app sets
/// another one.
enum Art {
    nonisolated(unsafe) static var folder = Bundle.main.resourceURL!.appendingPathComponent("Art")
}

/// The places of the game. Each has its own street, sky and giant. The order is
/// the one the shader uses for the ground.
enum World: String, Codable, CaseIterable, Identifiable {
    case city, sunset, ice, sky, desert, orbit, lava, stage
    var id: String { rawValue }
    var index: Int { World.allCases.firstIndex(of: self)! }
    var place: Place { Place.all[index] }
    var title: String { place.name }
}

/// What `worlds.json` says about a place. The pictures were drawn from it too.
struct Place {
    enum Air: String, Decodable { case none, snow, petal, dust, star, ember, confetti }
    /// Things that stand in a gap between the houses, and things too tall for
    /// the pavement.
    static let plants = ["pine", "palm", "cherry", "palmneon", "rocket"]
    static let tall = Set(plants + ["torii", "dish"])

    var name: String
    var giant: String
    var hot: Color3  // the color of its power
    var arches: [Color3]
    var air: Air
    var cover: Float  // how much the road hides what it mirrors
    var night: Color3
    var fog: Color3
    var road: [Color3]
    var walk: Color3
    var big: [Bool]  // for each of its six things
    var plant: Int?  // which of them grows in a gap

    private struct Raw: Decodable {
        var name, giant, hot, walk: String
        var arches, sky, road, props: [String]
        var air: Air
        var cover: Float
    }
    private init(_ r: Raw) {
        (name, giant, hot, air, cover, walk) = (r.name, r.giant, Color3(r.hot), r.air, r.cover, Color3(r.walk))
        (arches, road) = (r.arches.map { Color3($0) }, r.road.map { Color3($0) })
        (night, fog) = (Color3(r.sky[0]), Color3(r.sky[2]))
        big = r.props.map(Self.tall.contains)
        plant = Self.plants.lazy.compactMap { r.props.firstIndex(of: $0) }.first
    }
    static let all: [Place] = {
        do { return try JSONDecoder().decode([Raw].self, from: Data(contentsOf: Art.folder.appendingPathComponent("worlds.json"))).map(Place.init) } catch { fatalError("The places are missing: \(error)") }
    }()
}

/// Where each picture of a place is on its sheet, in pixels.
struct Kit {
    struct Spot {
        var x, y, w, h: Float
        /// Left, top, right and bottom edge.
        var box: SIMD4<Float> { [x, y, x + w, y + h] }
        var flipped: SIMD4<Float> { [x + w, y, x, y + h] }
    }
    var giant, sky, planet, pair: Spot
    var sides, ends, roofs, signs, props: [Spot]
    var top, hold, front, side: [Spot]  // for the left and the right foot

    private struct Raw: Decodable { var at: [String: [Float]] }
    static let all: [Kit] = World.allCases.map { world in
        do {
            let at = try JSONDecoder().decode(Raw.self, from: Data(contentsOf: Art.folder.appendingPathComponent("\(world.rawValue).json"))).at
            func spot(_ name: String) -> Spot {
                guard let s = at[name] else { fatalError("\(world.rawValue) has no \(name)") }
                return Spot(x: s[0], y: s[1], w: s[2], h: s[3])
            }
            func row(_ name: String, _ count: Int) -> [Spot] { (0..<count).map { spot("\(name)\($0)") } }
            func feet(_ name: String) -> [Spot] { [spot("\(name)-left"), spot("\(name)-right")] }
            return Kit(
                giant: spot("giant"), sky: spot("sky"), planet: spot("planet"), pair: spot("pair"), sides: row("side", 5), ends: row("end", 3), roofs: row("roof", 2), signs: row("sign", 5), props: row("prop", 6),
                top: feet("top"), hold: feet("hold"), front: feet("front"), side: feet("side"))
        } catch { fatalError("The pictures of \(world.rawValue) are missing: \(error)") }
    }
}
