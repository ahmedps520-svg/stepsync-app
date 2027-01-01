import AVFoundation
import Foundation

/// A song, bundled or brought by the player.
struct Song: Codable, Identifiable, Equatable, Hashable {
    enum Origin: String, Codable { case bundled, own }
    var id: String
    var title: String
    var artist: String
    var origin = Origin.bundled
    var file: String
    var world: World
    var bpm: Double
    var duration: Double
    var volume: Float = 1  // evens out loud and quiet recordings
    /// Where the best part starts, for the preview.
    var hook = 30.0
    var genre = ""
    /// How demanding its steps are, from 1 to 4. Songs added by an older version
    /// get it the next time they are heard.
    var rating: Int?
    /// Who to credit, word for word as the licence asks.
    var credit: String?
    var link: String?
    var licence: String?
    var isFree = false
    var added: Date?

    static func == (a: Song, b: Song) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var url: URL {
        switch origin {
        case .bundled: Bundle.main.resourceURL!.appending(path: "Music/\(file)")
        case .own: Library.folder.appending(path: file)
        }
    }
    var length: String { Duration.seconds(duration).formatted(.time(pattern: .minuteSecond)) }
}

/// Every song there is, and what the game heard in them.
@MainActor @Observable
final class Library {
    static let shared = Library()
    nonisolated static let folder: URL = {
        let f = URL.applicationSupportDirectory.appending(path: "Own music")
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()

    private(set) var bundled: [Song] = []
    private(set) var own: [Song] = []
    /// What is being prepared right now, from 0 to 1.
    private(set) var working: (title: String, done: Double)?
    private var heard: [String: Analysis] = [:]

    private init() {
        if let url = Bundle.main.url(forResource: "songs", withExtension: "json", subdirectory: "Music"), let data = try? Data(contentsOf: url) {
            do { bundled = try JSONDecoder().decode([Song].self, from: data) } catch { print("Songs: \(error)") }
        }
        if let data = try? Data(contentsOf: Self.folder.appending(path: "list.json")) { own = (try? JSONDecoder().decode([Song].self, from: data)) ?? [] }
    }
    var all: [Song] { own + bundled }
    func song(_ id: String) -> Song? { all.first { $0.id == id } }
    func songs(in world: World) -> [Song] { bundled.filter { $0.world == world } }

    private func save() {
        try? JSONEncoder().encode(own).write(to: Self.folder.appending(path: "list.json"), options: .atomic)
    }

    /// The beats of a song. Bundled songs bring theirs along.
    func analysis(of song: Song) async throws -> Analysis {
        if let a = heard[song.id] { return a }
        let saved = song.url.deletingPathExtension().appendingPathExtension("beats")
        if let data = try? Data(contentsOf: saved), let a = try? PropertyListDecoder().decode(Analysis.self, from: data), a.version == Analysis.version {
            heard[song.id] = a
            rate(song, a)
            return a
        }
        let url = song.url
        let a = try await Task.detached(priority: .userInitiated) { try Analysis(samples: Importer.mono(url)) }.value
        heard[song.id] = a
        rate(song, a)
        if song.origin == .own { try? PropertyListEncoder.binary.encode(a).write(to: saved) }
        return a
    }

    private func rate(_ song: Song, _ a: Analysis) {
        guard song.origin == .own, song.rating == nil else { return }
        Task {
            let rating = await Task.detached(priority: .utility) { Rating.of(a, seed: song.id) }.value
            guard let i = own.firstIndex(of: song) else { return }
            own[i].rating = rating
            save()
        }
    }

    /// Brings in the music of any audio or video file. The video is not kept.
    func add(_ source: URL, title: String) async throws -> Song {
        let id = "own-" + UUID().uuidString.prefix(8).lowercased()
        let target = Self.folder.appending(path: id + ".m4a")
        working = (title, 0)
        defer { working = nil }
        let info = try await Importer.convert(source, to: target) { done in Task { @MainActor in if self.working != nil { self.working?.done = 0.6 * done } } }
        do {
            working?.done = 0.65
            let (a, rating) = try await Task.detached(priority: .userInitiated) {
                let a = try Analysis(samples: Importer.mono(target))
                return (a, Rating.of(a, seed: id))
            }.value
            working?.done = 1
            try PropertyListEncoder.binary.encode(a).write(to: Self.folder.appending(path: id + ".beats"))
            let peak = a.parts.first { $0.mood == .peak }.map { a.beats[min(a.beats.count - 1, max(0, a.first + 4 * $0.bar))] }
            let song = Song(
                id: id, title: info.title ?? title, artist: info.artist ?? "My music", origin: .own, file: id + ".m4a", world: World.allCases[own.count % World.allCases.count],
                bpm: a.bpm.rounded(), duration: a.duration, volume: info.volume, hook: peak ?? a.duration * 0.3, rating: rating, added: .now)
            heard[id] = a
            own.insert(song, at: 0)
            save()
            return song
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
    }
    func remove(_ song: Song) {
        guard song.origin == .own else { return }
        own.removeAll { $0.id == song.id }
        heard[song.id] = nil
        try? FileManager.default.removeItem(at: song.url)
        try? FileManager.default.removeItem(at: song.url.deletingPathExtension().appendingPathExtension("beats"))
        save()
    }
    func change(_ song: Song, title: String? = nil, world: World? = nil) {
        guard let i = own.firstIndex(of: song) else { return }
        if let title, !title.trimmingCharacters(in: .whitespaces).isEmpty { own[i].title = title }
        if let world { own[i].world = world }
        save()
    }
}

extension PropertyListEncoder {
    static var binary: PropertyListEncoder {
        let e = PropertyListEncoder()
        e.outputFormat = .binary
        return e
    }
}

/// Reads sound out of audio and video files.
enum Importer {
    enum Problem: LocalizedError {
        case silent, locked, unreadable, long
        var errorDescription: String? {
            switch self {
            case .silent: "This file has no sound in it."
            case .locked: "This file is copy protected, so Step Sync cannot open it."
            case .unreadable: "Step Sync cannot read this file. Try an MP3, M4A, WAV or a video."
            case .long: "This is longer than 12 minutes. Cut it first."
            }
        }
    }
    struct Info: Sendable {
        var title: String?
        var artist: String?
        var volume: Float
    }

    private static func settings(_ hz: Double, _ channels: Int) -> [String: Any] {
        [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: hz, AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false]
    }

    /// A copy of a file from the Files app. One in iCloud comes down first.
    static func fetch(_ url: URL) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            let copy = URL.temporaryDirectory.appending(path: UUID().uuidString + "." + url.pathExtension)
            var failure: NSError?
            var problem: Error?
            NSFileCoordinator().coordinate(readingItemAt: url, error: &failure) { safe in
                do { try FileManager.default.copyItem(at: safe, to: copy) } catch { problem = error }
            }
            if let failure { throw failure }
            if let problem { throw problem }
            return copy
        }.value
    }

    /// Saves the sound as stereo AAC at 44.1 kHz, which the player needs.
    static func convert(_ source: URL, to target: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> Info {
        let asset = AVURLAsset(url: source)
        guard let (tracks, duration, locked) = try? await (asset.loadTracks(withMediaType: .audio), asset.load(.duration), asset.load(.hasProtectedContent)) else { throw Problem.unreadable }
        if locked { throw Problem.locked }
        guard let track = tracks.first else { throw Problem.silent }
        if duration.seconds > 720 { throw Problem.long }
        var info = Info(volume: 1)
        for item in (try? await asset.load(.commonMetadata)) ?? [] {
            if item.commonKey == .commonKeyTitle { info.title = try? await item.load(.stringValue) }
            if item.commonKey == .commonKeyArtist { info.artist = try? await item.load(.stringValue) }
        }
        try? FileManager.default.removeItem(at: target)
        let level = try await Task.detached(priority: .userInitiated) { () -> Float in
            let reader = try AVAssetReader(asset: asset)
            let out = AVAssetReaderAudioMixOutput(audioTracks: [track], audioSettings: settings(44100, 2))
            guard reader.canAdd(out) else { throw Problem.unreadable }
            reader.add(out)
            let file = try AVAudioFile(forWriting: target, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000], commonFormat: .pcmFormatFloat32, interleaved: false)
            guard reader.startReading() else { throw Problem.unreadable }
            var sum = 0.0, count = 0
            while let block = out.copyNextSampleBuffer() {
                guard let data = try? block.dataBuffer?.dataBytes() else { continue }
                let frames = data.count / 8
                guard frames > 0, let b = AVAudioPCMBuffer(pcmFormat: Player.format, frameCapacity: AVAudioFrameCount(frames)), let to = b.floatChannelData else { continue }
                b.frameLength = b.frameCapacity
                data.withUnsafeBytes { raw in
                    let p = raw.bindMemory(to: Float.self)
                    for i in 0..<frames {
                        let (l, r) = (p[2 * i], p[2 * i + 1])
                        to[0][i] = l
                        to[1][i] = r
                        sum += Double(l * l + r * r) / 2
                    }
                }
                count += frames
                try file.write(from: b)
                progress(min(1, block.presentationTimeStamp.seconds / max(1, duration.seconds)))
            }
            guard reader.status == .completed, count > 0 else { throw Problem.unreadable }
            return Float((sum / Double(count)).squareRoot())
        }.value
        guard level > 0.0008 else {
            try? FileManager.default.removeItem(at: target)
            throw Problem.silent
        }
        // As loud as the bundled songs, without pushing quiet ones into distortion.
        info.volume = min(1.6, max(0.35, 0.17 / level))
        return info
    }

    /// The whole file as mono samples at 22,050 Hz, for the analysis.
    static func mono(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Analysis.rate, channels: 1, interleaved: false)!
        guard let converter = AVAudioConverter(from: file.processingFormat, to: format) else { throw Problem.unreadable }
        converter.downmix = true
        var samples: [Float] = []
        samples.reserveCapacity(Int(Double(file.length) * Analysis.rate / file.processingFormat.sampleRate) + 4096)
        let chunk: AVAudioFrameCount = 32768
        guard let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunk), let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { throw Problem.unreadable }
        var problem: Error?
        while true {
            output.frameLength = 0
            let status = converter.convert(to: output, error: nil) { _, state in
                if file.framePosition >= file.length {
                    state.pointee = .endOfStream
                    return nil
                }
                do { try file.read(into: input, frameCount: chunk) } catch { problem = error }
                state.pointee = input.frameLength > 0 ? .haveData : .endOfStream
                return input
            }
            if let p = output.floatChannelData?[0] { samples.append(contentsOf: UnsafeBufferPointer(start: p, count: Int(output.frameLength))) }
            if status != .haveData || output.frameLength == 0 { break }
        }
        if let problem { throw problem }
        return samples
    }
}
