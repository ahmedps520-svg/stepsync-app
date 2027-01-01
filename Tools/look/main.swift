// Draws pictures of the printed scene on a Mac without starting the app.
// `look library.metallib prints folder`
import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let device = MTLCreateSystemDefaultDevice()!
print(device.name)
let library = try! device.makeLibrary(URL: URL(fileURLWithPath: arguments[1]))
let printer = Printer(device: device, library: library, output: .bgra8Unorm, prints: URL(fileURLWithPath: arguments[2]))!

func save(_ texture: MTLTexture, _ name: String) {
    let w = texture.width, h = texture.height
    var bytes = [UInt8](repeating: 0, count: 4 * w * h)
    texture.getBytes(&bytes, bytesPerRow: 4 * w, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    let data = CGDataProvider(data: Data(bytes) as CFData)!
    let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
    let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4 * w, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: arguments[3]).appendingPathComponent(name + ".jpg") as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
    CGImageDestinationFinalize(out)
}
let points = (width: Float(393), height: Float(852)), density: Float = 2
let size = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(points.width * density), height: Int(points.height * density), mipmapped: false)
size.usage = [.renderTarget, .shaderRead]
size.storageMode = .shared
let output = device.makeTexture(descriptor: size)!

// A few tiles of every kind.
func sample(_ now: Double) -> [Note] {
    [
        Note(time: now + 0.02, foot: .left), Note(time: now + 0.34, foot: .right), Note(time: now + 0.62, foot: .left, pair: true), Note(time: now + 0.62, foot: .right, pair: true),
        Note(time: now + 0.9, foot: .right, length: 0.8), Note(time: now + 1.1, foot: .left), Note(time: now + 1.35, foot: .left), Note(time: now + 1.85, foot: .left),
    ]
}
let feet = PretendFeet()
var number = 0
func run(_ name: String, _ world: World, _ shot: Show.Shot, sneaker: String = "first", at start: Double = 31.2, zones: [Zone] = [], fever: Bool = false, camera: [Double]? = nil, drop: Bool = false, scatter: Int = 0) {
    let show = Show(world: world, sneaker: sneaker, shot: shot)
    show.low = [.home: 520, .check: 610]
    let end = start + 0.5
    let round = Round(chart: Chart(notes: zones.isEmpty ? sample(end) : [], zones: zones.map { Zone(kind: $0.kind, from: end + $0.from, to: end + $0.to) }, length: 90), rules: .init(level: .normal, camera: false))
    round.report = { event in if case .hit(let foot, let judgement, _, _, _) = event { show.hit(foot, judgement) } }
    var film: Film?, picture: Picture?
    if let camera, let buffer = feet.picture(camera, at: start) {
        var gray = Gray()
        gray.shrink(buffer)
        let around = gray.surroundings()
        number += 1
        film = Film(gain: max(1.7, min(5, 0.2 / (around.spread + 0.012))), glow: camera.map { $0 > 0 ? 0.9 : 0 }, focus: 0.42)
        picture = Picture(buffer: buffer, number: number, mean: around.mean, columns: around.columns, rows: around.rows)
    }
    var time = start - 2, pressed = false
    while time < end + 0.05 {
        round.update(time)
        if !pressed, time >= end {
            pressed = true
            if shot == .play, zones.isEmpty { round.press(.left, at: end + 0.02) }
            if shot == .check { show.step(.left, at: [0.27, 0.36]) }
            if drop { show.drop() }
        }
        if scatter > 0, abs(time - start) < 1.0 / 120 { show.scatter(scatter) }
        var now = Show.Now()
        now.time = time
        now.beat = time * 2
        now.bass = 0.7
        now.tiles = round.tiles[...]
        now.zones = round.chart.zones
        now.fever = fever
        now.moving = true
        now.film = film
        show.advance(1.0 / 60, now, width: points.width, height: points.height, density: density)
        time += 1.0 / 60
    }
    for _ in 0..<8 { printer.draw(show, picture, into: output, wait: true) }
    save(output, name)
    print(name, "shapes", show.shapes.count, String(format: "%.1f ms", printer.load))
    printer.forget()
}
for (i, world) in World.allCases.enumerated() { run("world-\(world.index)-\(world.rawValue)", world, .play, sneaker: Shoes.all[i].id, at: 31.2 + 7 * Double(i), fever: i == 7) }
run("camera", .city, .play, at: 12, camera: [0.9, 0])
run("camera-fever", .sunset, .play, at: 12, fever: true, camera: [0, 0])
run("check", .city, .check, at: 12, camera: [0.9, 0])
run("freeze", .ice, .play, at: 12, zones: [Zone(kind: .freeze, from: 0.3, to: 1.4)])
run("shuffle", .city, .play, at: 14, zones: [Zone(kind: .shuffle, from: -0.2, to: 1.4)], drop: true)
run("home", .desert, .home, at: 20.3)
run("mine", .stage, .mine, at: 20.3)
run("results", .sky, .results, at: 20.3, scatter: 16)
for name in ["first", "circuit", "legend"] { run("shoes-\(name)", .orbit, .shoes, sneaker: name, at: 20) }

// The drawn feet stand still. Nothing may look like a step.
let model = Sync(contentsOf: URL(fileURLWithPath: arguments[2]).deletingLastPathComponent().appendingPathComponent("Core/sync.json"))
for (name, gap) in [("even", 0.0), ("uneven", 0.5)] {
    for start in [100.0, 907.3, 2000.6] {
        let motion = Motion(sync: model)
        model?.reset()
        var gray = Gray(), dice = Dice(name), log: [String] = [], t = 0.0
        while t < 12 {
            if let buffer = feet.picture([0, 0], at: start + t) { gray.shrink(buffer) }
            let r = motion.update(gray: gray.pixels, time: (start + t) * 1000)
            for (i, f) in r.feet.enumerated() where f.started {
                if let map = motion.map { print("MAP \(name) \(t) pose \(motion.pose.map { ($0 * 1000).rounded() / 1000 }) " + map.cells.enumerated().filter { $0.1 > 0.05 }.map { "\($0.0 % map.columns),\($0.0 / map.columns):\(Int($0.1 * 100))" }.joined(separator: " ")) }
                log.append(String(format: "%.2f:%d%@ %.2f/%.2f", t, i, f.fresh ? "" : "(same)", f.level, f.need)) }
            if name == "even", start == 100, t < 0.01 || abs(t - 1) < 0.01 { print("GRAY \(t) " + Data(gray.pixels.map { UInt8(max(0, min(255, $0))) }).base64EncodedString() + " END") }
            t += 1.0 / 30 + gap * dice.roll() * dice.roll() * dice.roll() * 0.2
        }
        print("STILL \(name) from \(start): \(log.joined(separator: " | "))")
    }
}
