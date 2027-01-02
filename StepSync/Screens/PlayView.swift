import SwiftUI

struct PlayView: View {
    let game: Game
    private var feet: Bool { game.plan.input == .feet }

    var body: some View {
        GeometryReader { g in
            let inset = g.safeAreaInsets, full = CGSize(width: g.size.width, height: g.size.height + inset.top + inset.bottom)
            ZStack(alignment: .topLeading) {
                if !feet { TouchPad(game: game).ignoresSafeArea() }
                if [.playing, .over, .paused, .counting].contains(game.phase) { Hud(game: game, bare: game.failed).allowsHitTesting(game.phase == .playing) }
                Group {
                    if game.phase == .playing || game.phase == .over { words(full, inset) }
                    sign.frame(width: full.width).offset(y: full.height * (game.failed ? 0.42 : 0.27) - inset.top)
                    if let n = game.count { counting(n).frame(width: full.width).offset(y: full.height * 0.3 - inset.top) }
                }
                .allowsHitTesting(false)
                if game.phase == .check { CheckView(game: game).transition(.opacity) }
                if game.phase == .paused { PauseView(game: game).transition(.opacity) }
                if game.phase == .lost { LostView(game: game).transition(.opacity) }
                if let problem = game.problem { Trouble(game: game, text: problem) }
            }
            .animation(.easeOut(duration: 0.18), value: game.phase)
            .animation(.easeOut(duration: 0.12), value: game.banner?.id)
            .animation(.easeOut(duration: 0.12), value: game.count)
        }
    }
    @ViewBuilder private func words(_ full: CGSize, _ inset: EdgeInsets) -> some View {
        let place = Show.Layout(width: Float(full.width), height: Float(full.height), inset: [Float(inset.top), Float(inset.bottom)])
        ForEach(Foot.allCases, id: \.self) { foot in
            if let v = game.verdict, v.foot == foot {
                VerdictView(v: v).id(v.id).frame(width: CGFloat(2 * place.half))
                    .offset(x: CGFloat(place.lanes[foot.rawValue] - place.half), y: CGFloat(place.top) - inset.top - 30)
            }
        }
        if game.combo > 1 { Streak(count: game.combo, times: game.multiplier).frame(width: full.width).offset(y: full.height * 0.88 - inset.top - 30) }
    }
    @ViewBuilder private var sign: some View {
        if let b = game.banner, game.phase == .playing { Sign(title: b.title, text: b.text, color: color(b.kind)).transition(.scale(scale: 1.3).combined(with: .opacity)) }
        if game.phase == .over { Sign(title: game.failed ? "Failed" : "Done!", color: game.failed ? .foot(.left) : .gold) }
    }
    private func color(_ kind: Game.Banner.Kind) -> Color {
        switch kind {
        case .fever, .good: .gold
        case .freeze: .foot(.right)
        case .bad: .bad
        case .shuffle, .drop: .white
        }
    }
    private func counting(_ n: Int) -> some View {
        VStack(spacing: 30) {
            Text("\(n)").font(.big(104)).foregroundStyle(Color.gold).shadow(color: Color(hex: 0xb85a10), radius: 0, y: 8).outlined(.edge, 5, drop: 5).id(n).transition(.scale(scale: 1.4).combined(with: .opacity)).accessibilityLabel("\(n)")
            if game.plan.first { Tip(text: feet ? "Step when a tile lands in its frame. Keep your foot down on long tiles." : "Tap when a tile lands in its frame. Left half for the left foot, right half for the right. Stay on long tiles.") }
        }
    }

    /// The word for a step stands at the frame of its foot.
    struct VerdictView: View {
        var v: Game.Verdict
        @State private var here = false
        @State private var gone = false
        private var color: Color { v.judgement == .perfect ? .gold : v.judgement == nil || v.judgement == .miss ? .bad : .white }
        var body: some View {
            VStack(spacing: 4) {
                Text(v.title).font(.big(14)).foregroundStyle(color)
                if let h = v.hint { Text(h).font(.text(18)) }
            }
            .lineLimit(1).fixedSize().outlined(.edge, 2, drop: 2).frame(height: 20, alignment: .bottom)
            .scaleEffect(here ? 1 : 1.5).offset(y: here ? 0 : 6).opacity(gone ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 0.09)) { here = true }
                withAnimation(.easeIn(duration: 0.16).delay(0.5)) { gone = true }
            }
        }
    }
    struct Streak: View {
        var count: Int
        var times: Int
        var body: some View {
            VStack(spacing: 7) {
                Text("\(count)").font(.big(28)).foregroundStyle(count >= 50 ? Color(hex: 0xff9430) : count >= 20 ? .gold : .white).contentTransition(.identity)
                Text(times > 1 ? "in a row, ×\(times)" : "in a row").font(.text(20))
            }
            .outlined(.edge, 2, drop: 2).accessibilityElement(children: .combine)
        }
    }
    /// Big letters over the street.
    struct Sign: View {
        var title: String
        var text: String?
        var color = Color.white
        var body: some View {
            VStack(spacing: 14) {
                Text(title).font(.big(34)).foregroundStyle(color).outlined(.edge, 4, drop: 5)
                if let text { Text(text).font(.text(24)).outlined(.edge, 2, drop: 2) }
            }
            .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 24)
        }
    }
    struct Tip: View {
        var text: String
        var body: some View { Text(text).font(.text(22)).foregroundStyle(Color(hex: 0x2b0f2e)).multilineTextAlignment(.center).padding(16).background(.white).framed().padding(.horizontal, 36) }
    }
}

/// The card of the song with its waves and points, the energy and Fever.
struct Hud: View {
    let game: Game
    /// Only the energy is left to see, once it is gone.
    var bare = false
    @State private var spin = false
    @State private var hurt = false
    var body: some View {
        let song = game.plan.song
        VStack(spacing: 18) {
            HStack(spacing: 16) {
                HStack(spacing: 12) {
                    Cover(song: song, size: 42).clipShape(.circle).overlay { Circle().fill(Color.edge).frame(width: 8) }.padding(4).background(Color.edge, in: .circle)
                        .rotationEffect(.degrees(spin ? 360 : 0)).animation(.linear(duration: 3.2).repeatForever(autoreverses: false), value: spin).onAppear { spin = true }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(song.title).font(.text(21)).lineLimit(1).minimumScaleFactor(0.75)
                        Text(song.artist).font(.text(16)).foregroundStyle(Color.soft).lineLimit(1)
                        Wave(bars: game.wave, share: game.progress).frame(height: 12).padding(.top, 4)
                    }
                    Text(game.score.formatted()).font(.big(15)).foregroundStyle(Color.gold).lineLimit(1).minimumScaleFactor(0.5).frame(minWidth: 62, alignment: .trailing)
                }
                .padding(.horizontal, 12).padding(.top, 11).padding(.bottom, 8).plate()
                Tool(.pause, "Pause") { game.pause() }
            }
            .opacity(bare ? 0 : 1).accessibilityHidden(bare)
            HStack(spacing: 13) {
                let color = game.energy > 0.5 ? Color(hex: 0x54d97a) : game.energy > 0.3 ? .gold : .foot(.left)
                HStack(spacing: 12) {
                    Icon(.heart).fill(hurt ? .white : color).frame(width: 24, height: 24).outlined(.edge, 2).scaleEffect(hurt ? 1.35 : 1)
                    Meter(value: game.energy, color: hurt ? .white : color, height: 15)
                }
                .accessibilityElement().accessibilityLabel("Energy").accessibilityValue("\(Int((game.energy * 100).rounded())) percent")
                flame.opacity(bare ? 0 : 1)
            }
            .onChange(of: game.energy) { old, new in
                guard new < old - 0.02 else { return }
                hurt = true
                withAnimation(.easeOut(duration: 0.3)) { hurt = false }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 6)
    }
    /// Good steps fill the flame. When it is full, Fever begins.
    private var flame: some View {
        Icon(.flame).fill(Color(hex: 0x4a2f8a))
            .overlay { Icon(.flame).fill(game.isFever ? Color(hex: 0xff9430) : .gold).mask(alignment: .bottom) { Rectangle().frame(height: (28 * game.charge).rounded()) } }
            .frame(width: 28, height: 28).outlined(.edge, 2).scaleEffect(game.isFever ? 1.15 : 1)
            .accessibilityElement().accessibilityLabel("Fever").accessibilityValue("\(Int(game.charge * 100)) percent")
    }
}
/// How loud the song is, and how much of it is over.
struct Wave: View {
    var bars: [Int]
    var share: Double
    var body: some View {
        Canvas { c, size in
            guard !bars.isEmpty else { return }
            let step = size.width / CGFloat(bars.count), at = Int(share * Double(bars.count))
            for (i, n) in bars.enumerated() {
                let h = size.height * CGFloat(n) / 8
                c.fill(Path(CGRect(x: step * CGFloat(i), y: size.height - h, width: step * 0.66, height: h)), with: .color(i <= at ? .gold : Color(hex: 0x6b55a8)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// One step with each foot shows that the camera sees them, and starts the song.
struct CheckView: View {
    let game: Game
    @State private var light = false
    @State private var d = Director.shared
    private let p = Profile.shared
    var body: some View {
        let s = p.save.settings, both = game.checked == [true, true]
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                Tool(.back, "Back") { d.quit() }
                Spacer(minLength: 0)
                if s.side == .rear, game.camera.hasLight {
                    Tool(.light, "Light", on: light) {
                        light.toggle()
                        game.camera.setLight(light)
                    }
                }
                if s.side == .rear {
                    Chip(s.wide ? "Closer" : "See more", wide: false) {
                        p.save.settings.wide.toggle()
                        light = false
                        game.reopen()
                    }
                }
                Tool(.flip, s.side == .rear ? "Front camera" : "Rear camera") {
                    p.save.settings.side = s.side == .rear ? .front : .rear
                    light = false
                    game.reopen()
                }
            }
            .padding(.top, 4)
            // The line between the feet can be dragged.
            Color.clear.contentShape(.rect).padding(.horizontal, -24)
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global).onChanged { if let x = d.show.divider(at: Float($0.location.x)) { game.camera.setDivider(Double(x)) } })
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(both ? "Both feet are there" : game.checked[0] ? "Now your right foot" : game.checked[1] ? "Now your left foot" : "One foot on each side").font(.text(30)).lineLimit(1).minimumScaleFactor(0.8)
                Text(advice(s, both)).foregroundStyle(Color.soft).lineLimit(3).minimumScaleFactor(0.8).frame(minHeight: 66, alignment: .topLeading).padding(.top, 3)
                HStack(spacing: 14) {
                    count(.left)
                    count(.right)
                    Spacer(minLength: 0)
                    Word(["Low sensitivity", "Normal sensitivity", "High sensitivity"][[.low, .normal, .high].firstIndex(of: s.sensitivity) ?? 1]) {
                        p.save.settings.sensitivity = s.sensitivity == .low ? .normal : s.sensitivity == .normal ? .high : .low
                        game.reopen()
                    }
                }
                .padding(.top, 4).padding(.bottom, 14)
                MainButton("Start", both ? .gold : .violet) { game.begin() }
            }
            .padding(.top, 14).begins(.check)
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
    }
    private func count(_ foot: Foot) -> some View {
        HStack(spacing: 7) {
            Color.foot(foot).frame(width: 14, height: 14)
            Text("\(foot == .left ? "Left" : "Right") \(game.seen[foot.rawValue])").font(.text(22))
        }
    }
    private func advice(_ s: Save.Settings, _ both: Bool) -> String {
        if game.dark { return "It is too dark to see your feet. Turn on a light." }
        if game.shaky { return "Hold the phone a little steadier." }
        if both { return "Here comes the song." }
        if game.checked.contains(true) { return "Lift it, stomp, slide it or tap your toes. If the wrong side lights up, drag the line between your feet." }
        return s.side == .rear ? "Hold the phone above your feet, screen up. Then move one of them." : "Lean the phone against something on the floor and step back until you see both feet. Then move one of them."
    }
}

/// A dark page over the game.
struct Page<Content: View>: View {
    var title: String
    var strength = 0.8
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 18) {
            Text(title).font(.big(30)).foregroundStyle(Color.gold).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5).outlined(.edge, 4, drop: 4)
            content
        }
        .padding(.horizontal, 28).frame(maxWidth: .infinity, maxHeight: .infinity).sheeted(strength)
    }
}
struct PauseView: View {
    let game: Game
    var body: some View {
        Page(title: "Paused") {
            Text("\(game.plan.song.title), \(Int((game.progress * 100).rounded()))% done").font(.text(22)).foregroundStyle(Color.soft).multilineTextAlignment(.center).padding(.bottom, 14)
            MainButton("Keep going") { game.resume() }
            MainButton("Start over", .violet) { Director.shared.again() }
            MainButton("Leave", .violet) { Director.shared.quit() }
        }
    }
}
/// Five seconds to go on with a lost song.
struct LostView: View {
    let game: Game
    private var title: String {
        if game.buying { return "One moment" }
        return switch game.offer {
        case .paid(let price): "Continue for \(price)"
        case .kept: "Use my continue"
        default: "Free continue"
        }
    }
    private var note: String {
        if let notice = game.notice { return notice }
        if game.slow { return "The App Store takes long. You can leave now. If the payment still arrives, you get the continue for the next song you lose." }
        let pro = Store.shared.pro
        return switch game.offer {
        case .paid: pro ? "Today’s free continue is used." : "With Step Sync Pro, one continue a day is free."
        case .kept: "You already paid for this one."
        default: pro ? "Your free continue of the day, with Pro." : "You get one free continue a day."
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text("Continue?").font(.big(28)).outlined(.edge, 4, drop: 4).accessibilityAddTraits(.isHeader)
            Text("\(game.left)").font(.big(72)).foregroundStyle(Color.gold).shadow(color: Color(hex: 0xb85a10), radius: 0, y: 6).contentTransition(.identity).padding(.vertical, 18).opacity(game.buying ? 0.35 : 1).accessibilityLabel("\(game.left) seconds left")
            Text("You made it through \(Int((game.progress * 100).rounded()))% of \(game.plan.song.title). Go on right where you stopped, with full energy.").font(.text(22)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.8).padding(.bottom, 24)
            VStack(spacing: 18) {
                MainButton(title, size: 17) { game.goOn() }.disabled(game.buying)
                MainButton("Not now", .violet, size: 17) { game.decline() }.disabled(game.buying && !game.slow)
            }
            Text(note).font(.text(18)).foregroundStyle(Color.soft).multilineTextAlignment(.center).lineLimit(3).frame(minHeight: 46, alignment: .top).padding(.top, 14)
        }
        .padding(.horizontal, 28).padding(.bottom, 8)
    }
}
struct Trouble: View {
    let game: Game
    var text: String
    var body: some View {
        Page(title: game.plan.input == .feet ? "No camera" : "No song", strength: 0.95) {
            Text(text).font(.text(22)).multilineTextAlignment(.center).padding(.bottom, 14)
            if game.plan.input == .feet {
                MainButton("Use my fingers") {
                    var p = game.plan
                    p.input = .fingers
                    Director.shared.swap(p)
                }
                MainButton("Open Settings", .violet) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            }
            MainButton("Back", .violet) { Director.shared.quit() }
        }
    }
}
