import AVFoundation
import Foundation

/// Plays songs and effects, and knows which spot of the song is in the
/// player's ears at any moment.
@MainActor
final class Player {
    static let shared = Player()
    /// Every song and every effect has this format, imported ones are converted.
    nonisolated static let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!

    private let engine = AVAudioEngine()
    private let song = AVAudioPlayerNode()
    private let speed = AVAudioUnitVarispeed()
    private let filter = AVAudioUnitEQ(numberOfBands: 1)
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var sounds: [Sound: AVAudioPCMBuffer] = [:]
    private var file: AVAudioFile?
    private var built = false

    private var zero = 0.0  // the host time of second 0 of the song
    private var first = 0.0  // where in the song the node started
    private var held: Double?  // where the song stands while it does not run
    private var generation = 0
    private var volume: Float = 1
    private var settled = 0.0
    private(set) var isPlaying = false
    private(set) var duration = 0.0
    var effects: Float = 1
    /// Called when the song is over.
    var ended: (() -> Void)?
    /// Called when a phone call or pulled headphones took the sound away.
    var interrupted: (() -> Void)?

    nonisolated static func now() -> Double { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }

    private init() {
        func on(_ name: Notification.Name, _ object: Any? = nil, _ matters: @escaping @Sendable (Notification) -> Bool) {
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] note in
                if matters(note) { MainActor.assumeIsolated { self?.lost() } }
            }
        }
        on(AVAudioSession.interruptionNotification) { $0.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue }
        on(AVAudioSession.routeChangeNotification) { $0.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue }
        on(.AVAudioEngineConfigurationChange, engine) { _ in true }
    }
    private func lost() {
        guard isPlaying else { return }
        pause()
        interrupted?()
    }

    private func build() {
        built = true
        for node in [song, speed, filter] as [AVAudioNode] { engine.attach(node) }
        engine.connect(song, to: speed, format: Self.format)
        engine.connect(speed, to: filter, format: Self.format)
        engine.connect(filter, to: engine.mainMixerNode, format: Self.format)
        let low = filter.bands[0]
        (low.filterType, low.frequency, low.bypass) = (.lowPass, 650, true)
        for _ in 0..<8 {
            let v = AVAudioPlayerNode()
            engine.attach(v)
            engine.connect(v, to: engine.mainMixerNode, format: Self.format)
            voices.append(v)
        }
        for s in Sound.allCases { sounds[s] = s.render(Self.format) }
    }
    /// Without sound, for example during a phone call, the game still runs.
    @discardableResult
    func start() -> Bool {
        if !built { build() }
        if engine.isRunning { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try? session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
            engine.prepare()
            try engine.start()
            voices.forEach { $0.play() }
            return true
        } catch {
            print("Sound: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Songs

    /// Gets a song ready. `volume` evens out loud and quiet recordings.
    func load(_ url: URL, volume: Float = 1) throws {
        stop()
        let f = try AVAudioFile(forReading: url)
        guard f.length > 0, f.processingFormat == Self.format else { throw CocoaError(.fileReadCorruptFile) }
        file = f
        duration = Double(f.length) / f.processingFormat.sampleRate
        self.volume = volume
        held = 0
    }

    /// Starts at `time`, after `lead` seconds of silence.
    func play(from time: Double = 0, lead: Double = 0, rate: Float = 1, fadeIn: Double = 0) {
        guard let file else { return }
        let sound = start()
        generation += 1
        let mine = generation, hz = Self.format.sampleRate, wait = lead + 0.1
        song.stop()
        muffle(false)
        speed.rate = rate
        song.volume = fadeIn > 0 ? 0 : volume
        first = max(0, time)
        let begin = Self.now() + wait, frame = AVAudioFramePosition(first * hz)
        zero = begin - first / Double(rate)
        held = nil
        isPlaying = true
        if sound, frame < file.length {
            song.scheduleSegment(file, startingFrame: frame, frameCount: AVAudioFrameCount(file.length - frame), at: nil)
            song.play(at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: begin)))
        }
        if fadeIn > 0 { ramp(to: volume, fadeIn) }
        let rest = wait + max(0, duration - first) / Double(rate) + 0.1
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(rest))
            guard let self, generation == mine, isPlaying else { return }
            isPlaying = false
            held = duration
            ended?()
        }
    }
    func pause() {
        guard isPlaying else { return }
        held = heard()
        generation += 1
        isPlaying = false
        song.stop()
    }
    func stop() {
        generation += 1
        isPlaying = false
        if built { song.stop() }
        file = nil
        held = nil
    }
    /// Lets the song die away.
    func fade(_ seconds: Double = 0.5) {
        guard isPlaying else { return }
        held = heard()
        isPlaying = false
        generation += 1
        ramp(to: 0, seconds) { [weak self] in self?.song.stop() }
    }
    private func ramp(to goal: Float, _ seconds: Double, then: (@MainActor () -> Void)? = nil) {
        let mine = generation, from = song.volume
        Task { [weak self] in
            for i in 1...20 {
                try? await Task.sleep(for: .seconds(seconds / 20))
                guard let self, generation == mine else { return }
                song.volume = from + (goal - from) * Float(i) / 20
            }
            then?()
        }
    }
    /// Sounds like the next room, while a game is paused or lost.
    func muffle(_ on: Bool) { if built { filter.bands[0].bypass = !on } }
    /// The sad end of a lost game: the record slows down.
    func slowDown() {
        guard isPlaying else { return }
        held = heard()
        isPlaying = false
        generation += 1
        let mine = generation
        Task { [weak self] in
            for i in 1...24 {
                try? await Task.sleep(for: .milliseconds(40))
                guard let self, generation == mine else { return }
                speed.rate = 1 - 0.72 * Float(i) / 24
                song.volume = volume * (1 - Float(i) / 24)
            }
            self?.song.stop()
        }
    }

    /// The spot the speaker or the headphones play at a moment, in seconds.
    func heard(at host: Double = Player.now()) -> Double {
        if let held { return held }
        return (host - zero - AVAudioSession.sharedInstance().outputLatency) * Double(speed.rate)
    }
    /// The clocks of the sound chip and of the phone drift apart a little.
    /// Called for every frame, this keeps them together.
    func settle() {
        guard isPlaying, speed.rate == 1, Self.now() - settled > 0.25 else { return }
        settled = Self.now()
        guard let node = song.lastRenderTime, node.isHostTimeValid, let player = song.playerTime(forNodeTime: node), player.sampleTime > 0 else { return }
        let real = AVAudioTime.seconds(forHostTime: node.hostTime) - first - Double(player.sampleTime) / player.sampleRate
        let gap = real - zero
        if abs(gap) < 0.3 { zero += gap * 0.15 }
    }

    // MARK: - Effects

    func effect(_ sound: Sound, volume: Float = 1) {
        guard effects > 0, start(), let buffer = sounds[sound] else { return }
        let v = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        v.volume = volume * effects
        v.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !v.isPlaying { v.play() }
    }
}
