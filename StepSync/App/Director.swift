import MetalKit
import Observation
import SwiftUI

/// Runs the whole app: which screen is open, what the 3D scene shows and
/// which music plays behind the menus.
@MainActor @Observable
final class Director: NSObject, MTKViewDelegate {
    static let shared = Director()

    enum Screen: Equatable {
        case welcome, home, tour, songs, mine, locker, play, results
    }
    enum Sheet: String, Identifiable {
        case settings, pro, credits, missions
        var id: String { rawValue }
    }
    private(set) var screen: Screen
    private(set) var before: [Screen] = []
    var sheet: Sheet?
    /// The song whose card is open.
    var chosen: Plan?
    private(set) var game: Game?
    private(set) var outcome: Outcome?
    private(set) var gain: Profile.Gain?
    /// What plays behind the menus.
    private(set) var tune: Song?

    @ObservationIgnored let show: Show
    @ObservationIgnored private(set) var renderer: Renderer?
    @ObservationIgnored private var tuneBeats: Analysis?
    @ObservationIgnored private var last = CACurrentMediaTime()
    @ObservationIgnored private var quality = 1.0
    @ObservationIgnored private var checkedLoad = 0.0
    @ObservationIgnored private var request = 0
    @ObservationIgnored let robot: Bool
    /// Pictures per second, for the tests.
    @ObservationIgnored private(set) var drawn = 0

    private override init() {
        let profile = Profile.shared
        let arguments = ProcessInfo.processInfo.arguments
        robot = arguments.contains("-robot")
        screen = profile.save.welcomed || robot ? .home : .welcome
        show = Show(world: .city, skin: profile.sneaker.skin, shot: .home)
        super.init()
        apply()
        if let i = arguments.firstIndex(of: "-open"), arguments.count > i + 1 {
            let song = arguments.firstIndex(of: "-song").flatMap { arguments.count > $0 + 1 ? arguments[$0 + 1] : nil }
            Task { rehearse(arguments[i + 1], song) }
        }
    }

    /// Opens a screen right away, for the tests in the simulator.
    private func rehearse(_ name: String, _ id: String?) {
        let p = Profile.shared, song = id.flatMap(Library.shared.song) ?? Library.shared.bundled.first
        func plan(_ input: Save.Settings.Input) -> Plan? { song.map { Plan(song: $0, level: .normal, input: input, first: name == "first") } }
        switch name {
        case "welcome": screen = .welcome
        case "tour": go(.tour)
        case "songs": go(.songs)
        case "mine": go(.mine)
        case "locker": go(.locker)
        case "card": go(.songs); chosen = plan(.fingers)
        case "stage": if let s = Tour.next(p.save), let song = Library.shared.song(s.song) { go(.tour); chosen = Plan(song: song, level: s.level, input: .feet, stage: s) }
        case "play", "first": if let plan = plan(.fingers) { play(plan) }
        case "feet": if let plan = plan(.feet) { play(plan) }
        case "check": if let plan = plan(.feet) { play(plan); game?.robot = nil }
        default: sheet = Sheet(rawValue: name)
        }
        print("ROBOT open \(name) with \(Library.shared.bundled.count) songs, product list \(Store.shared.products.count)")
        Task {
            var before = drawn
            while true {
                try? await Task.sleep(for: .seconds(5))
                let g = game
                print("ROBOT \(screen) \(g.map { "\($0.phase)" } ?? "-") time \(String(format: "%.1f", Player.shared.heard())) score \(g?.score ?? outcome?.score ?? 0) combo \(g?.combo ?? outcome?.combo ?? 0) fps \((drawn - before) / 5) load \(String(format: "%.1f", renderer?.load ?? 0)) ms, problem \(g?.problem ?? "none")")
                if let o = outcome, g == nil { print("ROBOT result \(o.score) stars \(o.stars) counts \(o.counts) combo \(o.combo) holds \(o.holds) zones \(o.zones) fevers \(o.fevers) full \(o.full)") }
                before = drawn
            }
        }
    }

    /// Hands the settings to everyone who needs them.
    func apply() {
        let p = Profile.shared
        Haptics.isOn = p.save.settings.vibration
        Player.shared.effects = Float(p.save.settings.effects)
        show.reduceMotion = p.save.settings.calm || UIAccessibility.isReduceMotionEnabled
        show.skin = p.sneaker.skin
        p.store()
    }

    // MARK: - Screens

    func go(_ to: Screen) {
        guard to != screen else { return }
        Player.shared.effect(.tap, volume: 0.6)
        Haptics.select()
        before.append(screen)
        open(to)
    }
    func back() {
        Player.shared.effect(.back, volume: 0.6)
        Haptics.select()
        open(before.popLast() ?? .home)
    }
    private func open(_ to: Screen) {
        if to == .home { before = [] }
        withAnimation(.smooth(duration: 0.35)) { screen = to }
        switch to {
        case .locker:
            show.shot = .locker
        case .play: break
        case .results: show.shot = .results
        default: show.shot = .home
        }
        if to != .play, to != .results, tune == nil || !Player.shared.isPlaying { playTune() }
    }
    func welcomeDone() {
        Profile.shared.save.welcomed = true
        Profile.shared.store()
        open(.home)
    }

    // MARK: - Music behind the menus

    /// Plays a song from its best part, while the shoes dance to it.
    func listen(_ song: Song) {
        guard tune != song || !Player.shared.isPlaying else { return }
        request += 1
        let mine = request
        tune = song
        tuneBeats = nil
        show.world = song.world
        Task {
            guard let a = try? await Library.shared.analysis(of: song), request == mine, game == nil else { return }
            tuneBeats = a
            let hook = min(song.hook, max(0, song.duration - 20))
            guard (try? Player.shared.load(song.url, volume: song.volume * 0.75)) != nil else { return }
            Player.shared.ended = { [weak self] in
                self?.tune = nil
                self?.playTune()
            }
            Player.shared.interrupted = nil
            Player.shared.play(from: max(0, a.beats.last { $0 <= hook } ?? hook), fadeIn: 0.7)
        }
    }
    func playTune() {
        guard game == nil, screen != .welcome || tune == nil else { return }
        let songs = Library.shared.bundled
        guard let song = tune ?? songs.randomElement() else { return }
        tune = nil
        listen(song)
    }

    // MARK: - Playing

    /// Whether the free tier allows one more song.
    func allowed(_ plan: Plan) -> Bool {
        let p = Profile.shared
        p.newDay()
        if Store.shared.unlimited { return true }
        if plan.song.origin == .bundled, !plan.song.isFree, !plan.daily, plan.stage.map({ !Tour.worlds.prefix(Tour.free).contains($0.world) }) ?? true { return false }
        return p.save.playsToday < Profile.freeSongs
    }
    func play(_ plan: Plan) {
        guard allowed(plan) else {
            sheet = .pro
            return
        }
        chosen = nil
        request += 1
        tune = nil
        tuneBeats = nil
        Player.shared.stop()
        Player.shared.effect(.go, volume: 0.7)
        Haptics.thump()
        let game = Game(plan, show: show)
        if robot { game.robot = 1 }
        self.game = game
        outcome = nil
        if screen != .play, screen != .results { before.append(screen) }
        withAnimation(.smooth(duration: 0.3)) { screen = .play }
        UIApplication.shared.isIdleTimerDisabled = true
        Task { await game.prepare() }
    }
    func again() { if let plan = outcome?.plan ?? game?.plan { leave(); play(plan) } }
    /// Plays the same song another way, for example without the camera.
    func swap(_ plan: Plan) {
        leave()
        play(plan)
    }
    func quit() {
        leave()
        open(before.popLast() ?? .home)
    }
    private func leave() {
        game?.quit()
        game = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }
    private func ended(_ o: Outcome) {
        Profile.shared.save.playsToday += 1
        gain = Profile.shared.finish(o)
        outcome = o
        leave()
        open(.results)
        let song = o.plan.song
        tune = nil
        listen(song)
    }
    /// Leaves the results.
    func proceed() { open(before.popLast() ?? .home) }

    func active(_ on: Bool) {
        if on {
            last = CACurrentMediaTime()
            Profile.shared.newDay()
            if game == nil, screen != .welcome { playTune() }
        } else {
            game?.pause()
            if game == nil { Player.shared.pause() }
            Profile.shared.store()
        }
    }

    // MARK: - Drawing

    func attach(_ view: MTKView) {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 120
        view.delegate = self
        if renderer == nil, let library = device.makeDefaultLibrary() { renderer = Renderer(device: device, library: library, output: .bgra8Unorm) }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        let host = CACurrentMediaTime(), passed = host - last
        last = host
        var now: Show.Now
        if let game {
            now = game.tick(host)
            if let o = game.outcome {
                ended(o)
                return
            }
        } else {
            now = Show.Now()
            if let a = tuneBeats, Player.shared.isPlaying {
                Player.shared.settle()
                let t = Player.shared.heard(at: host)
                now.time = t
                now.beat = max(0, a.beat(at: t))
                (now.bass, now.treble) = a.level(at: t)
            } else {
                now.beat = host.truncatingRemainder(dividingBy: 4096) * 1.9
                (now.bass, now.treble) = (0.3, 0.2)
            }
        }
        guard let renderer, view.drawableSize.height > 0 else { return }
        show.rise = game != nil && game?.plan.input == .feet ? 0.30 : 0
        show.advance(passed, now, aspect: Float(view.drawableSize.width / view.drawableSize.height))
        guard let drawable = view.currentDrawable else { return }
        renderer.draw(show, into: drawable.texture, scale: quality, present: { $0.present(drawable) })
        drawn += 1
        // Keep it smooth on older phones: fewer pixels first, then fewer pictures.
        if host - checkedLoad > 1.5 {
            checkedLoad = host
            let budget = 1000 / Double(view.preferredFramesPerSecond)
            if renderer.load > budget * 0.85 {
                if quality > 0.66 { quality -= 0.12 } else if view.preferredFramesPerSecond > 60 { view.preferredFramesPerSecond = 60 }
            } else if renderer.load < budget * 0.45, quality < 1 { quality = min(1, quality + 0.06) }
        }
    }
}

/// The 3D scene behind everything.
struct SceneView: UIViewRepresentable {
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView()
        v.contentScaleFactor = min(2, UITraitCollection.current.displayScale)
        v.isUserInteractionEnabled = false
        Director.shared.attach(v)
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) {}
}

/// Takes the fingers, one half of the screen for each foot.
struct TouchPad: UIViewRepresentable {
    let game: Game
    final class Pad: UIView {
        var game: Game?
        private var held: [UITouch: Foot] = [:]
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches {
                let foot: Foot = t.location(in: self).x < bounds.midX ? .left : .right
                held[t] = foot
                game?.touch(foot, at: t.timestamp)
            }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { if let foot = held.removeValue(forKey: t) { game?.release(foot) } }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchesEnded(touches, with: event) }
    }
    func makeUIView(context: Context) -> Pad {
        let p = Pad()
        p.isMultipleTouchEnabled = true
        p.backgroundColor = .clear
        p.game = game
        return p
    }
    func updateUIView(_ p: Pad, context: Context) { p.game = game }
}
