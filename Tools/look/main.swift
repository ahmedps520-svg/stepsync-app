// Draws pictures of the street on a Mac without starting the app.
// `look library.metallib art folder`
import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let device = MTLCreateSystemDefaultDevice()!
print(device.name)
let library = try! device.makeLibrary(URL: URL(fileURLWithPath: arguments[1]))
Art.folder = URL(fileURLWithPath: arguments[2])
let painter = Painter(device: device, library: library, output: .bgra8Unorm)!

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
let size = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(points.width * density), height: Int(points.height * density), mipmapped: false)
size.usage = [.renderTarget, .shaderRead]
size.storageMode = .shared
let output = device.makeTexture(descriptor: size)!
let feet = PretendFeet()
for (i, still) in moments().enumerated() {
    let picture = still.camera.flatMap { feet.picture($0, at: 12) }.map { Picture(buffer: $0, number: i, light: 1) }
    painter.prepare(still.show.shownWorld, wait: true)
    for _ in 0..<8 { painter.draw(still.show, picture, into: output, wait: true) }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
    save(output, still.name)
    print(still.name, "pieces", still.show.street.count, String(format: "%.1f ms", painter.load))
    painter.forget()
}
