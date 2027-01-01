import Foundation
import Metal
import simd

/// Draws a `Show` into a texture.
final class Renderer {
    private struct Shape {
        var vertices: MTLBuffer
        var indices: MTLBuffer
        var count: Int
    }
    private static let samples = 4
    private static let light = MTLPixelFormat.rgba16Float
    private static let levels = 5

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let box, pyramid, rock, shoe, strip: Shape
    private let boxes, prisms, shoes, road, ground, sky, clear, sparks: MTLRenderPipelineState
    private let skyMapPass, bright, down, up, final: MTLRenderPipelineState
    private let writes, reads, back: MTLDepthStencilState
    private let skyMap: MTLTexture
    private var targets: Targets?
    private var ring: [MTLBuffer?] = [nil, nil, nil]
    private var turn = 0
    private let free = DispatchSemaphore(value: 3)
    /// How long the last pictures took on the graphics chip, in ms.
    private(set) var load = 0.0

    private struct Targets {
        var size: SIMD2<Int>
        var color, depth, scene: MTLTexture
        var bloom: [MTLTexture]
    }

    init?(device: MTLDevice, library: MTLLibrary, output: MTLPixelFormat) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
        func shape(_ m: Mesh) -> Shape {
            Shape(
                vertices: device.makeBuffer(bytes: m.vertices, length: MemoryLayout<Vertex>.stride * m.vertices.count)!,
                indices: device.makeBuffer(bytes: m.indices, length: 2 * m.indices.count)!, count: m.indices.count)
        }
        box = shape(.box())
        pyramid = shape(.prism(4))
        rock = shape(.prism(6))
        shoe = shape(.sneaker())
        strip = shape(.strip(48))

        enum Mix { case none, alpha, add }
        func pipeline(_ vertex: String, _ fragment: String, _ format: MTLPixelFormat, samples: Int = 1, depth: Bool = false, mix: Mix = .none) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = fragment
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = library.makeFunction(name: fragment)
            d.rasterSampleCount = samples
            if depth { d.depthAttachmentPixelFormat = .depth32Float }
            let c = d.colorAttachments[0]!
            c.pixelFormat = format
            if mix != .none {
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = mix == .alpha ? .sourceAlpha : .one
                c.destinationRGBBlendFactor = mix == .alpha ? .oneMinusSourceAlpha : .one
                c.sourceAlphaBlendFactor = .zero
                c.destinationAlphaBlendFactor = .one
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        func scene(_ v: String, _ f: String, _ mix: Mix = .none) throws -> MTLRenderPipelineState {
            try pipeline(v, f, Self.light, samples: Self.samples, depth: true, mix: mix)
        }
        do {
            boxes = try scene("boxVertex", "solidFragment")
            prisms = try scene("prismVertex", "solidFragment")
            shoes = try scene("shoeVertex", "shoeFragment")
            road = try scene("roadVertex", "roadFragment")
            ground = try scene("roadVertex", "groundFragment")
            sky = try scene("screenVertex", "skyFragment")
            clear = try scene("boxVertex", "solidFragment", .alpha)
            sparks = try scene("sparkVertex", "sparkFragment", .add)
            skyMapPass = try pipeline("screenVertex", "skyMapFragment", Self.light)
            bright = try pipeline("screenVertex", "brightFragment", Self.light)
            down = try pipeline("screenVertex", "downFragment", Self.light)
            up = try pipeline("screenVertex", "upFragment", Self.light, mix: .add)
            final = try pipeline("screenVertex", "finalFragment", output)
        } catch {
            print("Renderer: \(error)")
            return nil
        }
        func depth(_ compare: MTLCompareFunction, _ write: Bool) -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare
            d.isDepthWriteEnabled = write
            return device.makeDepthStencilState(descriptor: d)!
        }
        writes = depth(.less, true)
        reads = depth(.less, false)
        back = depth(.lessEqual, false)
        let map = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.light, width: 384, height: 192, mipmapped: false)
        map.usage = [.renderTarget, .shaderRead]
        map.storageMode = .private
        skyMap = device.makeTexture(descriptor: map)!
    }

    private func targets(_ width: Int, _ height: Int) -> Targets {
        if let t = targets, t.size == [width, height] { return t }
        func texture(_ w: Int, _ h: Int, _ format: MTLPixelFormat, samples: Int = 1) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, w), height: max(1, h), mipmapped: false)
            d.storageMode = .private
            d.usage = samples > 1 ? .renderTarget : [.renderTarget, .shaderRead]
            if samples > 1 {
                d.textureType = .type2DMultisample
                d.sampleCount = samples
                // These never need to leave the graphics chip.
                if device.supportsFamily(.apple1) { d.storageMode = .memoryless }
            }
            return device.makeTexture(descriptor: d)!
        }
        let t = Targets(
            size: [width, height], color: texture(width, height, Self.light, samples: Self.samples), depth: texture(width, height, .depth32Float, samples: Self.samples),
            scene: texture(width, height, Self.light), bloom: (1...Self.levels).map { texture(width >> $0, height >> $0, Self.light) })
        targets = t
        return t
    }

    /// Puts lists for the shaders one after another into one buffer.
    private struct Packer {
        var buffer: MTLBuffer
        var used = 0
        mutating func add<T>(_ list: [T]) -> Int {
            let at = used, size = MemoryLayout<T>.stride * list.count
            guard at + size <= buffer.length else { return 0 }
            list.withUnsafeBytes { if let p = $0.baseAddress { buffer.contents().advanced(by: at).copyMemory(from: p, byteCount: size) } }
            used = (at + size + 255) & ~255
            return at
        }
    }

    /// `scale` is the size of the 3D picture compared with the output.
    func draw(_ show: Show, into output: MTLTexture, scale: Double = 1, present: ((MTLCommandBuffer) -> Void)? = nil, wait: Bool = false) {
        free.wait()
        let need = MemoryLayout<Instance>.stride * (show.boxes.count + show.pyramids.count + show.rocks.count + show.clear.count) + MemoryLayout<Spark>.stride * show.sparks.count + 4096
        turn = (turn + 1) % ring.count
        if (ring[turn]?.length ?? 0) < need { ring[turn] = device.makeBuffer(length: need * 3 / 2, options: .storageModeShared) }
        guard let buffer = ring[turn], let commands = queue.makeCommandBuffer() else {
            free.signal()
            return
        }
        commands.addCompletedHandler { [weak self] done in
            guard let self else { return }
            let ms = (done.gpuEndTime - done.gpuStartTime) * 1000
            if ms > 0, ms < 1000 { load += (ms - load) * 0.05 }
            free.signal()
        }
        var pack = Packer(buffer: buffer)
        let boxAt = pack.add(show.boxes), pyramidAt = pack.add(show.pyramids), rockAt = pack.add(show.rocks)
        let clearAt = pack.add(show.clear), sparkAt = pack.add(show.sparks), shoeAt = pack.add(show.shoes)
        var frame = show.frame, view = show.view
        let length = MemoryLayout<FrameData>.stride
        let t = targets(max(16, Int(Double(output.width) * scale)), max(16, Int(Double(output.height) * scale)))

        func pass(_ target: MTLTexture, load: MTLLoadAction = .dontCare, _ body: (MTLRenderCommandEncoder) -> Void) {
            let p = MTLRenderPassDescriptor()
            p.colorAttachments[0].texture = target
            p.colorAttachments[0].loadAction = load
            p.colorAttachments[0].storeAction = .store
            guard let e = commands.makeRenderCommandEncoder(descriptor: p) else { return }
            e.setFragmentBytes(&frame, length: length, index: 0)
            body(e)
            e.endEncoding()
        }
        pass(skyMap) { e in
            e.setRenderPipelineState(skyMapPass)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }

        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = t.color
        p.colorAttachments[0].resolveTexture = t.scene
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].storeAction = .multisampleResolve
        p.depthAttachment.texture = t.depth
        p.depthAttachment.loadAction = .clear
        p.depthAttachment.clearDepth = 1
        p.depthAttachment.storeAction = .dontCare
        if let e = commands.makeRenderCommandEncoder(descriptor: p) {
            e.setFragmentBytes(&frame, length: length, index: 0)
            e.setFragmentTexture(skyMap, index: 0)
            e.setDepthStencilState(writes)
            func solids(_ shape: Shape, _ pipe: MTLRenderPipelineState, _ at: Int, _ count: Int) {
                guard count > 0 else { return }
                e.setRenderPipelineState(pipe)
                e.setVertexBuffer(shape.vertices, offset: 0, index: 0)
                e.setVertexBuffer(buffer, offset: at, index: 1)
                e.setVertexBytes(&frame, length: length, index: 2)
                e.drawIndexedPrimitives(type: .triangle, indexCount: shape.count, indexType: .uint16, indexBuffer: shape.indices, indexBufferOffset: 0, instanceCount: count)
            }
            solids(shoe, shoes, shoeAt, show.shoes.count)
            solids(box, boxes, boxAt, show.boxes.count)
            solids(pyramid, prisms, pyramidAt, show.pyramids.count)
            solids(rock, prisms, rockAt, show.rocks.count)
            func surface(_ pipe: MTLRenderPipelineState, _ size: SIMD4<Float>) {
                var size = size
                e.setRenderPipelineState(pipe)
                e.setVertexBuffer(strip.vertices, offset: 0, index: 0)
                e.setVertexBytes(&size, length: 16, index: 1)
                e.setVertexBytes(&frame, length: length, index: 2)
                e.drawIndexedPrimitives(type: .triangle, indexCount: strip.count, indexType: .uint16, indexBuffer: strip.indices, indexBufferOffset: 0)
            }
            surface(road, [2.25, 0, 14, 210])
            if show.world != .orbit { surface(ground, [150, show.world == .sky ? -7 : -0.35, 14, 230]) }
            e.setDepthStencilState(back)
            e.setRenderPipelineState(sky)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.setDepthStencilState(reads)
            solids(box, clear, clearAt, show.clear.count)
            if !show.sparks.isEmpty {
                e.setRenderPipelineState(sparks)
                e.setVertexBuffer(buffer, offset: sparkAt, index: 0)
                e.setVertexBytes(&frame, length: length, index: 1)
                e.setVertexBytes(&view, length: 64, index: 2)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: show.sparks.count)
            }
            e.endEncoding()
        }

        func copy(_ from: MTLTexture, _ to: MTLTexture, _ pipe: MTLRenderPipelineState, load: MTLLoadAction = .dontCare) {
            pass(to, load: load) { e in
                e.setRenderPipelineState(pipe)
                e.setFragmentTexture(from, index: 0)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            }
        }
        copy(t.scene, t.bloom[0], bright)
        for i in 1..<Self.levels { copy(t.bloom[i - 1], t.bloom[i], down) }
        for i in (1..<Self.levels).reversed() { copy(t.bloom[i], t.bloom[i - 1], up, load: .load) }
        pass(output) { e in
            e.setRenderPipelineState(final)
            e.setFragmentTexture(t.scene, index: 0)
            e.setFragmentTexture(t.bloom[0], index: 1)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        present?(commands)
        commands.commit()
        if wait { commands.waitUntilCompleted() }
    }
}
