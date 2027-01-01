import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Metal
#if canImport(UIKit)
import UIKit
#endif

/// The newest camera picture, and how much light it needs.
struct Picture {
    var buffer: CVPixelBuffer
    var number: Int
    var light: Float
}

/// Draws a `Show` into a texture.
final class Painter {
    /// Keep this in step with Shaders.metal.
    private struct Stage {
        var eye, fog, road0, road1, road2, pave, left, right, a, b, c: SIMD4<Float>
    }
    private struct Size: Equatable { var width, height: Int }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let street, blur, final: MTLRenderPipelineState
    private let always, solid, read: MTLDepthStencilState
    private let order: MTLBuffer
    private let ring: [MTLBuffer]
    private var turn = 0
    private let free = DispatchSemaphore(value: 3)

    private var kits: [World: MTLTexture] = [:]
    private var loading: Set<World> = []
    private let wear, blank: MTLTexture

    private var size: Size?
    private var color, shine, depth: MTLTexture!
    private var soft: [MTLTexture] = []

    private var cache: CVMetalTextureCache?
    private var bright, hue: MTLTexture?
    private var held: [Any] = []
    private var number = -1
    /// How long the last pictures took on the graphics chip, in ms.
    private(set) var load = 0.0

    init?(device: MTLDevice, library: MTLLibrary, output: MTLPixelFormat) {
        guard let queue = device.makeCommandQueue() else { return nil }
        (self.device, self.queue) = (device, queue)
        func pipeline(_ vertex: String, _ fragment: String, _ format: MTLPixelFormat, scene: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = fragment
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = library.makeFunction(name: fragment)
            for i in 0..<(scene ? 2 : 1) {
                let c = d.colorAttachments[i]!
                c.pixelFormat = format
                guard scene else { continue }
                c.isBlendingEnabled = true
                (c.sourceRGBBlendFactor, c.destinationRGBBlendFactor) = (.one, .oneMinusSourceAlpha)
                (c.sourceAlphaBlendFactor, c.destinationAlphaBlendFactor) = (.one, .oneMinusSourceAlpha)
            }
            if scene { d.depthAttachmentPixelFormat = .depth32Float }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        func rule(_ compare: MTLCompareFunction, _ write: Bool) -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            (d.depthCompareFunction, d.isDepthWriteEnabled) = (compare, write)
            return device.makeDepthStencilState(descriptor: d)!
        }
        do {
            street = try pipeline("streetVertex", "streetFragment", .rgba8Unorm, scene: true)
            blur = try pipeline("planeVertex", "blurFragment", .rgba8Unorm)
            final = try pipeline("planeVertex", "finalFragment", output)
        } catch {
            print("Painter: \(error)")
            return nil
        }
        (always, solid, read) = (rule(.always, false), rule(.lessEqual, true), rule(.lessEqual, false))
        var corners: [UInt16] = []
        for i in 0..<Street.most { corners += [0, 1, 2, 0, 2, 3].map { UInt16(4 * i + $0) } }
        order = device.makeBuffer(bytes: corners, length: 2 * corners.count, options: .storageModeShared)!
        ring = (0..<3).map { _ in device.makeBuffer(length: Street.most * 4 * MemoryLayout<Corner>.stride, options: .storageModeShared)! }
        guard let wear = Self.sheet("wear", device) else { return nil }
        self.wear = wear
        let one = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        blank = device.makeTexture(descriptor: one)!
        #if !targetEnvironment(simulator)
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        #endif
    }

    // MARK: - Pictures

    /// The alpha of the sheets says what shines, so the colors may not be
    /// multiplied by it.
    private static func sheet(_ name: String, _ device: MTLDevice) -> MTLTexture? {
        guard let source = CGImageSourceCreateWithURL(Art.folder.appendingPathComponent("\(name).png") as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            image.bitsPerPixel == 32, [.last, .premultipliedLast].contains(image.alphaInfo), [.orderDefault, .order32Big].contains(image.byteOrderInfo), var bytes = image.dataProvider?.data as Data?
        else {
            print("Painter: cannot read \(name)")
            return nil
        }
        if image.alphaInfo == .premultipliedLast {
            bytes.withUnsafeMutableBytes { p in
                for i in stride(from: 0, to: p.count - 3, by: 4) where p[i + 3] > 0 && p[i + 3] < 255 {
                    for c in i..<i + 3 { p[c] = UInt8(min(255, (Int(p[c]) * 255 + Int(p[i + 3]) / 2) / Int(p[i + 3]))) }
                }
            }
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: image.width, height: image.height, mipmapped: false)
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        bytes.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: image.bytesPerRow) }
        return t
    }
    /// Gets the pictures of a place. Returns whether they are there already.
    @discardableResult
    func prepare(_ world: World, wait: Bool = false) -> Bool {
        if kits[world] != nil { return true }
        if wait {
            kits[world] = Self.sheet(world.rawValue, device)
            return kits[world] != nil
        }
        guard loading.insert(world).inserted else { return false }
        DispatchQueue.global(qos: .userInitiated).async { [device] in
            let t = Self.sheet(world.rawValue, device)
            DispatchQueue.main.async { self.kits[world] = t }
        }
        return false
    }

    private func take(_ p: Picture) {
        guard p.number != number else { return }
        number = p.number
        var made: [MTLTexture] = [], keep: [Any] = [p.buffer]
        if cache == nil { CVPixelBufferLockBaseAddress(p.buffer, .readOnly) }
        for (plane, format) in [MTLPixelFormat.r8Unorm, .rg8Unorm].enumerated() {
            let width = CVPixelBufferGetWidthOfPlane(p.buffer, plane), height = CVPixelBufferGetHeightOfPlane(p.buffer, plane)
            if let cache {
                var t: CVMetalTexture?
                CVMetalTextureCacheCreateTextureFromImage(nil, cache, p.buffer, nil, format, width, height, plane, &t)
                guard let t, let texture = CVMetalTextureGetTexture(t) else { continue }
                made.append(texture)
                keep.append(t)
            } else {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
                guard let t = device.makeTexture(descriptor: d), let base = CVPixelBufferGetBaseAddressOfPlane(p.buffer, plane) else { continue }
                t.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: base, bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(p.buffer, plane))
                made.append(t)
            }
        }
        if cache == nil { CVPixelBufferUnlockBaseAddress(p.buffer, .readOnly) }
        if made.count == 2 { (bright, hue, held) = (made[0], made[1], keep) }
    }
    /// Lets go of the last camera picture.
    func forget() {
        (bright, hue, held, number) = (nil, nil, [], -1)
        if let cache { CVMetalTextureCacheFlush(cache, 0) }
    }

    // MARK: - Drawing

    private func resize(_ s: Size) {
        guard s != size else { return }
        size = s
        func target(_ width: Int, _ height: Int, _ format: MTLPixelFormat = .rgba8Unorm) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, width), height: max(1, height), mipmapped: false)
            d.storageMode = .private
            d.usage = format == .depth32Float ? .renderTarget : [.renderTarget, .shaderRead]
            return device.makeTexture(descriptor: d)!
        }
        (color, shine, depth) = (target(s.width, s.height), target(s.width, s.height), target(s.width, s.height, .depth32Float))
        let half = Size(width: (s.width + 1) / 2, height: (s.height + 1) / 2), small = Size(width: (s.width + 6) / 7, height: (s.height + 6) / 7)
        soft = [half, half, small, small].map { target($0.width, $0.height) }
    }

    #if canImport(UIKit)
    /// The street as it looks now.
    func picture(of show: Show) -> UIImage? {
        let width = show.grid.width * show.grid.scale, height = show.grid.height * show.grid.scale
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        draw(show, nil, into: t, wait: true)
        var bytes = [UInt8](repeating: 0, count: 4 * width * height)
        t.getBytes(&bytes, bytesPerRow: 4 * width, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let data = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4 * width, space: space, bitmapInfo: info, provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent).map { UIImage(cgImage: $0) }
    }
    #endif

    func draw(_ show: Show, _ picture: Picture?, into output: MTLTexture, wait: Bool = false, present: ((MTLCommandBuffer) -> Void)? = nil) {
        guard let kit = kits[show.shownWorld] else { return }
        free.wait()
        if let picture { take(picture) }
        resize(Size(width: show.grid.width, height: show.grid.height))
        guard let work = queue.makeCommandBuffer() else {
            free.signal()
            return
        }
        turn = (turn + 1) % ring.count
        let list = show.street, place = show.shownWorld.place, view = list.view
        if let from = list.bytes.baseAddress { ring[turn].contents().copyMemory(from: from, byteCount: list.bytes.count) }
        func four(_ c: Color3) -> SIMD4<Float> { [c.x, c.y, c.z, 1] }

        let pass = MTLRenderPassDescriptor()
        for (i, t) in [color, shine].enumerated() {
            pass.colorAttachments[i].texture = t
            pass.colorAttachments[i].loadAction = .clear
            pass.colorAttachments[i].storeAction = .store
        }
        pass.colorAttachments[0].clearColor = MTLClearColor(red: Double(place.night.x), green: Double(place.night.y), blue: Double(place.night.z), alpha: 1)
        pass.colorAttachments[1].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        if let e = work.makeRenderCommandEncoder(descriptor: pass) {
            var stage = Stage(
                eye: [view.width, view.height, view.horizon, view.unit], fog: four(place.fog), road0: four(place.road[0]), road1: four(place.road[1]), road2: four(place.road[2]), pave: four(place.walk), left: four(Ink.left), right: four(Ink.right),
                a: [view.high, show.ride.truncatingRemainder(dividingBy: 960), Float(show.shownWorld.index), place.cover], b: [show.light, show.pulse, show.middle, show.glow[0]], c: [show.glow[1], show.fade[0], show.fade[1], 0])
            e.setRenderPipelineState(street)
            e.setVertexBuffer(ring[turn], offset: 0, index: 0)
            e.setVertexBytes(&stage, length: MemoryLayout<Stage>.stride, index: 1)
            e.setFragmentBytes(&stage, length: MemoryLayout<Stage>.stride, index: 1)
            for (i, t) in [kit, wear, bright ?? blank, hue ?? blank].enumerated() { e.setFragmentTexture(t, index: i) }
            func cut(_ g: Street.Group, _ rule: MTLDepthStencilState, mirror: Bool = false, plus: Bool = false) {
                let r = list.ranges[g.rawValue]
                guard !r.isEmpty else { return }
                var way = SIMD2<Float>(mirror ? -1 : 1, plus ? 1 : 0)
                e.setDepthStencilState(rule)
                e.setVertexBytes(&way, length: 8, index: 2)
                e.setFragmentBytes(&way, length: 8, index: 2)
                e.drawIndexedPrimitives(type: .triangle, indexCount: 6 * r.count, indexType: .uint16, indexBuffer: order, indexBufferOffset: 12 * r.lowerBound)
            }
            cut(.sky, always)
            cut(.solid, solid, mirror: true)  // the reflection in the wet road
            cut(.ground, solid)
            cut(.solid, solid)
            cut(.light, read)
            cut(.game, always)
            cut(.spark, always, plus: true)
            cut(.front, always)
            e.endEncoding()
        }

        func plane(_ to: MTLTexture, _ state: MTLRenderPipelineState, _ from: [MTLTexture], _ values: [SIMD4<Float>]) {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = to
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            guard let e = work.makeRenderCommandEncoder(descriptor: pass) else { return }
            e.setRenderPipelineState(state)
            for (i, t) in from.enumerated() { e.setFragmentTexture(t, index: i) }
            for (i, v) in values.enumerated() {
                var v = v
                e.setFragmentBytes(&v, length: 16, index: i)
            }
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.endEncoding()
        }
        for (from, to, x, y) in [(shine!, soft[0], Float(1), Float(0)), (soft[0], soft[1], 0, 1), (soft[1], soft[2], 1, 0), (soft[2], soft[3], 0, 1)] {
            let w = 1 / Float(to.width), h = 1 / Float(to.height)
            plane(to, blur, [from], [[x * w, y * h, w, h]])
        }
        plane(output, final, [color, soft[1], soft[3]], [[Float(show.grid.scale), show.veil, show.dim, show.rage], four(place.night), four(show.hole)])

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
