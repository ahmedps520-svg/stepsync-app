import AVFoundation
import CoreMedia

/// Watches the feet. Each picture is turned into a small grey one, compared
/// with the one before and forgotten. Nothing is ever saved or sent.
final class FeetCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Side: String, Codable { case rear, front }
    enum Problem: LocalizedError {
        case denied, missing, broken
        var errorDescription: String? {
            switch self {
            case .denied: "Step Sync may not use the camera. You can allow it in Settings, or play with your fingers."
            case .missing: "This device has no camera Step Sync can use. You can play with your fingers."
            case .broken: "The camera did not start. Close other apps that use it and try again."
            }
        }
    }
    /// One compared picture. Times are host times in ms.
    struct Reading {
        var time: Double
        var result: Motion.Result
        var divider: Double
        var toes: [SIMD2<Double>]
    }

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "camera", qos: .userInteractive)
    private let output = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private var side = Side.rear
    private var motion = Motion()
    private var readings: [Reading] = []
    private let lock = NSLock()
    private var wantsBoth = false
    private var toes = [SIMD2(0.25, 0.5), SIMD2(0.75, 0.5)]
    private var gray: [Float] = []

    static var exists: Bool { AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil }
    static func allowed() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .video)
        default: false
        }
    }

    // MARK: - Starting and stopping

    func start(_ side: Side, wide: Bool, sensitivity: Motion.Sensitivity) async throws {
        guard Self.exists else { throw Problem.missing }
        guard await Self.allowed() else { throw Problem.denied }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            queue.async { [self] in
                do {
                    try prepare(side, wide)
                    motion = Motion(sensitivity: sensitivity, sync: Sync(contentsOf: Bundle.main.url(forResource: "sync", withExtension: "json")))
                    toes = [SIMD2(0.25, 0.5), SIMD2(0.75, 0.5)]
                    if !session.isRunning { session.startRunning() }
                    done.resume()
                } catch { done.resume(throwing: error) }
            }
        }
    }
    func stop() {
        queue.async { [self] in
            light(false)
            if session.isRunning { session.stopRunning() }
            _ = take()
        }
    }

    private func prepare(_ side: Side, _ wide: Bool) throws {
        self.side = side
        let position: AVCaptureDevice.Position = side == .rear ? .back : .front
        let all: [AVCaptureDevice.DeviceType] = wide && side == .rear ? [.builtInUltraWideCamera, .builtInWideAngleCamera] : [.builtInWideAngleCamera]
        guard let device = all.lazy.compactMap({ AVCaptureDevice.default($0, for: .video, position: position) }).first else { throw Problem.missing }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .inputPriority
        session.automaticallyConfiguresApplicationAudioSession = false
        session.inputs.forEach { session.removeInput($0) }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw Problem.broken }
        session.addInput(input)
        if session.outputs.isEmpty {
            guard session.canAddOutput(output) else { throw Problem.broken }
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            session.addOutput(output)
        }
        // Upright pictures. The front camera is mirrored, so left is left there too.
        if let c = output.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
            if c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = side == .front
            }
        }
        // The smallest picture with 60 per second. More than 1280 wide only costs time.
        func rate(_ f: AVCaptureDevice.Format) -> Double { f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0 }
        let formats = device.formats.filter {
            let size = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
            return CMFormatDescriptionGetMediaSubType($0.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange && size.width >= 640 && size.width <= 1920
        }
        let best = formats.min { a, b in
            let x = CMVideoFormatDescriptionGetDimensions(a.formatDescription), y = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
            let fast = (rate(a) >= 60, rate(b) >= 60)
            if fast.0 != fast.1 { return fast.0 }
            return abs(Int(x.width) - 1280) < abs(Int(y.width) - 1280)
        }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        if let best {
            device.activeFormat = best
            let fps = CMTimeScale(min(60, rate(best)))
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: fps)
            device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: fps)
        }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isSmoothAutoFocusSupported { device.isSmoothAutoFocusEnabled = true }
        if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
        self.device = device
    }

    var hasLight: Bool { device?.hasTorch ?? false }
    func setLight(_ on: Bool) { queue.async { [self] in light(on) } }
    private func light(_ on: Bool) {
        guard let device, device.hasTorch, device.isTorchActive != on, (try? device.lockForConfiguration()) != nil else { return }
        if on { try? device.setTorchModeOn(level: 0.5) } else { device.torchMode = .off }
        device.unlockForConfiguration()
        motion.settle(Player.now() * 1000 + 250)
    }
    /// Where the line between the feet is, nil lets it follow them.
    func setDivider(_ x: Double?) {
        queue.async { [self] in
            motion.auto = x == nil
            if let x { motion.divider = x }
        }
    }
    /// Tells the detector that the song asks for both feet now.
    func expectBoth(_ both: Bool) { lock.withLock { wantsBoth = both } }

    /// What happened since the last call.
    func take() -> [Reading] {
        lock.withLock {
            defer { readings = [] }
            return readings
        }
    }

    // MARK: - Pictures

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let image = CMSampleBufferGetImageBuffer(sample) else { return }
        var time = CMSampleBufferGetPresentationTimeStamp(sample)
        if let clock = session.synchronizationClock { time = CMSyncConvertTime(time, from: clock, to: CMClockGetHostTimeClock()) }
        shrink(image)
        motion.both = lock.withLock { wantsBoth }
        let ms = time.seconds * 1000
        let result = motion.update(gray: gray, time: ms)
        if let map = motion.map { for i in 0...1 where result.feet[i].moving { toes[i] += (toe(map, i) - toes[i]) * 0.3 } }
        let reading = Reading(time: ms, result: result, divider: motion.divider, toes: toes)
        lock.withLock {
            readings.append(reading)
            if readings.count > 120 { readings.removeFirst(60) }
        }
    }

    /// The far end of what moves on one side is where the toes are.
    private func toe(_ map: Motion.Map, _ i: Int) -> SIMD2<Double> {
        var spots: [SIMD2<Double>] = []
        for (n, v) in map.cells.enumerated() where v > 0.3 {
            let p = SIMD2((Double(n % map.columns) + 0.5) / Double(map.columns), (Double(n / map.columns) + 0.5) / Double(map.rows))
            if (p.x > motion.divider) == (i == 1) { spots.append(p) }
        }
        guard spots.count > 1 else { return toes[i] }
        spots.sort { side == .rear ? $0.y < $1.y : $0.y > $1.y }
        let end = spots.prefix((spots.count + 2) / 3)
        return end.reduce(.zero, +) / Double(end.count)
    }

    /// A grey copy, 160 pixels wide.
    private func shrink(_ image: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0)?.assumingMemoryBound(to: UInt8.self) else { return }
        let w = CVPixelBufferGetWidthOfPlane(image, 0), h = CVPixelBufferGetHeightOfPlane(image, 0), row = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        let width = Motion.width, height = (width * h / w + 4) / 8 * 8, dots = 3
        if gray.count != width * height { gray = [Float](repeating: 0, count: width * height) }
        func spots(_ size: Int, _ count: Int) -> [Int] { (0..<count * dots).map { min(size - 1, Int((Double($0) + 0.5) / Double(dots) * Double(size) / Double(count))) } }
        let columns = spots(w, width), rows = spots(h, height)
        gray.withUnsafeMutableBufferPointer { out in
            for y in 0..<height {
                for x in 0..<width {
                    var sum = 0
                    for a in 0..<dots {
                        let line = base + rows[y * dots + a] * row
                        for b in 0..<dots { sum += Int(line[columns[x * dots + b]]) }
                    }
                    out[y * width + x] = Float(sum) / Float(dots * dots)
                }
            }
        }
    }
}
