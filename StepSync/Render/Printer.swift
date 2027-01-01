import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Metal

/// The newest camera picture and the brightness around each spot of it.
struct Picture {
    var buffer: CVPixelBuffer
    var number: Int
    var mean: [UInt8]
    var columns: Int
    var rows: Int
}

/// Draws a `Show` into a texture.
final class Printer {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let floor, dark, solid: MTLRenderPipelineState
    private let soles, shoes, blank: MTLTexture
    private var ring: [MTLBuffer?] = [nil, nil, nil]
    private var turn = 0
    private let free = DispatchSemaphore(value: 3)
    private var cache: CVMetalTextureCache?
    private var camera: MTLTexture?
    private var mean: MTLTexture?
    private var held: [Any] = []
    private var number = -1
    /// How long the last pictures took on the graphics chip, in ms.
    private(set) var load = 0.0

    /// `prints` is the folder with the pictures of soles and shoes.
    init?(device: MTLDevice, library: MTLLibrary, output: MTLPixelFormat, prints: URL) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
        func pipeline(_ vertex: String, _ fragment: String, _ mix: (MTLBlendFactor, MTLBlendFactor)?) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = fragment
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = library.makeFunction(name: fragment)
            let c = d.colorAttachments[0]!
            c.pixelFormat = output
            if let mix {
                c.isBlendingEnabled = true
                (c.sourceRGBBlendFactor, c.destinationRGBBlendFactor) = mix
                (c.sourceAlphaBlendFactor, c.destinationAlphaBlendFactor) = (.zero, .one)
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        do {
            floor = try pipeline("floorVertex", "floorFragment", nil)
            dark = try pipeline("shapeVertex", "shapeFragment", (.destinationColor, .zero))
            solid = try pipeline("shapeVertex", "shapeFragment", (.one, .oneMinusSourceAlpha))
        } catch {
            print("Printer: \(error)")
            return nil
        }
        let empty = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: 1, height: 1, mipmapped: false)
        guard let blank = device.makeTexture(descriptor: empty), let work = queue.makeCommandBuffer(), let copy = work.makeBlitCommandEncoder() else { return nil }
        self.blank = blank
        func stack(_ kind: String, _ width: Int, _ height: Int, _ format: MTLPixelFormat) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: true)
            d.textureType = .type2DArray
            d.arrayLength = Shoes.all.count
            guard let t = device.makeTexture(descriptor: d) else { return nil }
            for (i, s) in Shoes.all.enumerated() {
                guard var bytes = Self.pixels(prints.appendingPathComponent("\(kind)-\(s.id).png"), width, height) else {
                    print("Printer: no picture of \(kind)-\(s.id)")
                    continue
                }
                if format == .r8Unorm { bytes = (0..<width * height).map { bytes[4 * $0 + 3] } }
                let row = bytes.count / height
                t.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, slice: i, withBytes: bytes, bytesPerRow: row, bytesPerImage: bytes.count)
            }
            copy.generateMipmaps(for: t)
            return t
        }
        guard let soles = stack("sole", 200, 520, .r8Unorm), let shoes = stack("shoe", 240, 480, .rgba8Unorm) else { return nil }
        (self.soles, self.shoes) = (soles, shoes)
        copy.endEncoding()
        work.commit()
        #if !targetEnvironment(simulator)
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        #endif
    }

    /// Four bytes per pixel, the colors already multiplied by the last one.
    private static func pixels(_ url: URL, _ width: Int, _ height: Int) -> [UInt8]? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4 * width * height)
        let done = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4 * width, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return done ? bytes : nil
    }

    private func take(_ p: Picture) {
        guard p.number != number else { return }
        number = p.number
        let width = CVPixelBufferGetWidthOfPlane(p.buffer, 0), height = CVPixelBufferGetHeightOfPlane(p.buffer, 0)
        if let cache {
            var t: CVMetalTexture?
            CVMetalTextureCacheCreateTextureFromImage(nil, cache, p.buffer, nil, .r8Unorm, width, height, 0, &t)
            if let t, let texture = CVMetalTextureGetTexture(t) {
                camera = texture
                held = [t, p.buffer]
            }
        } else {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: width, height: height, mipmapped: false)
            CVPixelBufferLockBaseAddress(p.buffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(p.buffer, .readOnly) }
            if let t = device.makeTexture(descriptor: d), let base = CVPixelBufferGetBaseAddressOfPlane(p.buffer, 0) {
                t.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: base, bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(p.buffer, 0))
                camera = t
            }
        }
        // A new one each time, the chip may still be reading the last.
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: p.columns, height: p.rows, mipmapped: false)
        mean = device.makeTexture(descriptor: d)
        mean?.replace(region: MTLRegionMake2D(0, 0, p.columns, p.rows), mipmapLevel: 0, withBytes: p.mean, bytesPerRow: p.columns)
    }
    /// Lets go of the last camera picture.
    func forget() {
        (camera, mean, held, number) = (nil, nil, [], -1)
        if let cache { CVMetalTextureCacheFlush(cache, 0) }
    }

    func draw(_ show: Show, _ picture: Picture?, into target: MTLTexture, wait: Bool = false, present: ((MTLCommandBuffer) -> Void)? = nil) {
        free.wait()
        if let picture { take(picture) }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let work = queue.makeCommandBuffer(), let e = work.makeRenderCommandEncoder(descriptor: pass) else {
            free.signal()
            return
        }
        var sheet = show.sheet
        if camera == nil { sheet.floor.w = 0 }
        e.setRenderPipelineState(floor)
        e.setFragmentBytes(&sheet, length: MemoryLayout<Sheet>.stride, index: 0)
        e.setFragmentTexture(camera ?? blank, index: 0)
        e.setFragmentTexture(mean ?? blank, index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        let shapes = show.shapes, size = MemoryLayout<Shape>.stride
        if !shapes.isEmpty {
            turn = (turn + 1) % ring.count
            if ring[turn] == nil || ring[turn]!.length < shapes.count * size { ring[turn] = device.makeBuffer(length: max(64, shapes.count * 2) * size, options: .storageModeShared) }
            if let buffer = ring[turn] {
                shapes.withUnsafeBytes { buffer.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
                e.setVertexBytes(&sheet, length: MemoryLayout<Sheet>.stride, index: 0)
                e.setVertexBuffer(buffer, offset: 0, index: 1)
                e.setFragmentTexture(soles, index: 0)
                e.setFragmentTexture(shoes, index: 1)
                for (i, from) in show.cuts.enumerated() {
                    let to = i + 1 < show.cuts.count ? show.cuts[i + 1] : shapes.count
                    guard to > from else { continue }
                    var covers: Float = i % 2 == 1 ? 1 : 0
                    e.setRenderPipelineState(covers > 0 ? solid : dark)
                    e.setVertexBufferOffset(from * size, index: 1)
                    e.setFragmentBytes(&covers, length: 4, index: 1)
                    e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: to - from)
                }
            }
        }
        e.endEncoding()
        present?(work)
        let keep = held
        work.addCompletedHandler { [weak self] b in
            _ = keep
            self?.free.signal()
            let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
            DispatchQueue.main.async { if let self { self.load += (ms - self.load) * 0.08 } }
        }
        work.commit()
        if wait { work.waitUntilCompleted() }
    }
}
