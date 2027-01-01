// Draws pictures of the 3D scene on a Mac without starting the app.
// `look library.metallib folder`
import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let device = MTLCreateSystemDefaultDevice()!
print(device.name)
let library = try! device.makeLibrary(URL: URL(fileURLWithPath: arguments[1]))
let renderer = Renderer(device: device, library: library, output: .bgra8Unorm)!

func save(_ texture: MTLTexture, _ name: String) {
    let w = texture.width, h = texture.height
    var bytes = [UInt8](repeating: 0, count: 4 * w * h)
    texture.getBytes(&bytes, bytesPerRow: 4 * w, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    let data = CGDataProvider(data: Data(bytes) as CFData)!
    let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
    let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4 * w, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: arguments[2]).appendingPathComponent(name + ".jpg") as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
    CGImageDestinationFinalize(out)
}
let size = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 590, height: 1278, mipmapped: false)
size.usage = [.renderTarget, .shaderRead]
size.storageMode = .shared
let output = device.makeTexture(descriptor: size)!
let square = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1024, height: 1024, mipmapped: false)
square.usage = size.usage
square.storageMode = .shared
let tile = device.makeTexture(descriptor: square)!

// A few tiles of every kind.
func sample(_ now: Double) -> [Note] {
    [
        Note(time: now + 0.02, foot: .left), Note(time: now + 0.34, foot: .right), Note(time: now + 0.62, foot: .left, pair: true), Note(time: now + 0.62, foot: .right, pair: true),
        Note(time: now + 0.9, foot: .right, length: 0.8), Note(time: now + 1.1, foot: .left), Note(time: now + 1.35, foot: .left), Note(time: now + 1.85, foot: .left),
    ]
}
func run(_ name: String, _ world: World, _ shot: Show.Shot, skin: Skin = Skins.all[0].skin, at start: Double = 31.2, zones: [Zone] = [], fever: Bool = false, fast: Bool = false) {
    let output = shot == .icon ? tile : output
    let show = Show(world: world, skin: skin, shot: shot)
    let end = start + 0.5
    let round = Round(chart: Chart(notes: zones.isEmpty ? sample(end) : [], zones: zones.map { Zone(kind: $0.kind, from: end + $0.from, to: end + $0.to) }, length: 90), rules: .init(level: .normal, camera: false))
    round.report = { event in
        if case .hit(let foot, let judgement, _, _, let pair) = event { show.hit(foot, judgement, pair: pair) }
    }
    var time = start - 2, pressed = false
    let began = Date()
    while time < end + 0.05 {
        round.update(time)
        if !pressed, shot == .play, time >= end, zones.isEmpty {
            pressed = true
            round.press(.left, at: end + 0.02)
        }
        var now = Show.Now()
        now.time = time
        now.beat = time * 2
        now.bass = 0.7
        now.treble = 0.5
        now.speed = 17
        now.tiles = round.tiles[...]
        now.zones = round.chart.zones
        now.fever = fever
        show.advance(1.0 / 60, now, aspect: Float(output.width) / Float(output.height))
        time += 1.0 / 60
    }
    for _ in 0..<(fast ? 1 : 12) { renderer.draw(show, into: output, wait: true) }
    save(output, name)
    print(name, "boxes", show.boxes.count, "prisms", show.pyramids.count + show.rocks.count, "sparks", show.sparks.count, String(format: "%.1f ms, %.1f s", renderer.load, Date().timeIntervalSince(began)))
}
for (i, world) in World.allCases.enumerated() { run("world-\(world.index)-\(world.rawValue)", world, .play, at: 31.2 + 7 * Double(i), fever: i == 7) }
run("freeze", .ice, .play, at: 12, zones: [Zone(kind: .freeze, from: 0.3, to: 1.4)])
run("shuffle", .city, .play, at: 14, zones: [Zone(kind: .shuffle, from: -0.2, to: 1.4)])
for (i, n) in [0, 5, 7].enumerated() { run("icon-\(i)", .sunset, .icon, skin: Skins.all[n].skin, at: 20.02) }
run("home", .sunset, .home, at: 20.3)
run("results", .stage, .results, at: 20.3)
for (i, s) in Skins.all.enumerated() { run("shoe-\(i)", .orbit, .locker, skin: s.skin, at: 20 + Double(i) * 1.3, fast: true) }
