import SwiftUI

struct PlayView: View {
    let game: Game
    private var feet: Bool { game.plan.input == .feet }

    var body: some View {
        GeometryReader { g in
            let inset = g.safeAreaInsets, full = CGSize(width: g.size.width, height: g.size.height + inset.top + inset.bottom)
            let place = Show.Layout(width: Float(full.width), height: Float(full.height), inset: [Float(inset.top), Float(inset.bottom)])
            ZStack(alignment: .topLeading) {
                if !feet { TouchPad(game: game).ignoresSafeArea() }
                if [.playing, .over, .paused, .counting].contains(game.phase) { Hud(game: game).allowsHitTesting(game.phase == .playing) }
                if game.phase == .playing || game.phase == .over {
                    ForEach(Foot.allCases, id: \.self) { foot in
                        if let v = game.verdict, v.foot == foot {
                            VerdictView(v: v, paper: game.plan.song.world.look.sheet).id(v.id).allowsHitTesting(false)
                                .offset(x: CGFloat(place.lanes[foot.rawValue] - place.half), y: CGFloat(place.top) - inset.top - 36)
                        }
                    }
                }
                Group {
                    if let b = game.banner, game.phase == .playing { Sign(title: b.title, text: b.text, large: true).transition(.opacity) }
                    if game.phase == .counting, game.plan.first { Sign(title: feet ? "Step when a tile lands in its frame" : "Tap when a tile lands in its frame", text: feet ? "Keep your foot down on long tiles." : "Left half for the left foot, right half for the right. Keep your finger down on long tiles.") }
                    if game.phase == .over { Sign(title: game.failed ? "Out of energy" : "That’s the song", large: true) }
                }
                .frame(width: full.width).offset(y: full.height * 0.2).allowsHitTesting(false)
                if let n = game.count {
                    Text("\(n)").font(.strong(150)).tracking(-7).frame(width: full.width).offset(y: full.height * 0.33 - inset.top).allowsHitTesting(false).accessibilityLabel("\(n)")
                }
                if game.phase == .check { CheckView(game: game).transition(.opacity) }
                if game.phase == .paused { PauseView(game: game).transition(.opacity) }
                if let problem = game.problem { Trouble(game: game, text: problem) }
            }
            .animation(.easeOut(duration: 0.18), value: game.phase)
            .animation(.easeOut(duration: 0.14), value: game.banner?.id)
        }
    }

    /// The word for a step stands at the frame of its foot.
    struct VerdictView: View {
        var v: Game.Verdict
        var paper: Color
        @State private var here = false
        @State private var gone = false
        var body: some View {
            HStack(spacing: 5) {
                Text(v.title).font(.strong(23)).tracking(-0.5)
                if let h = v.hint { Text(h).font(.plain(17)) }
            }
            .fixedSize().padding(.horizontal, 6).padding(.top, 2).padding(.bottom, 3).background(paper, in: .rect(cornerRadius: 4))
            .offset(y: here ? 0 : 7).opacity(gone ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 0.1)) { here = true }
                withAnimation(.easeIn(duration: 0.16).delay(0.5)) { gone = true }
            }
        }
    }
    /// White words on a block of ink.
    struct Sign: View {
        var title: String
        var text: String?
        var large = false
        var body: some View {
            VStack(spacing: 1) {
                Text(title).font(.strong(large ? 34 : 20)).tracking(large ? -1 : -0.3).contentTransition(.numericText())
                if let text { Text(text).font(.plain(17)) }
            }
            .multilineTextAlignment(.center).foregroundStyle(.white).padding(.horizontal, 20).padding(.vertical, 12).background(Color.ink, in: .rect(cornerRadius: 6)).padding(.horizontal, 30)
        }
    }
}

/// Points, steps in a row, Fever and how much of the song is left.
struct Hud: View {
    let game: Game
    var body: some View {
        VStack(spacing: 9) {
            Meter(value: game.progress, height: 5)
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.score.formatted()).font(.strong(32)).tracking(-1).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text(game.combo < 2 ? " " : "\(game.combo) in a row\(game.multiplier > 1 ? ", ×\(game.multiplier)" : "")").font(.plain(16)).monospacedDigit()
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    gauge("Fever", game.charge, game.isFever ? game.plan.song.world.look.words(.left) : .ink)
                    if game.plan.canFail { gauge("Energy", game.energy, game.energy < 0.3 ? game.plan.song.world.look.words(.left) : .ink) }
                }
                .padding(.top, 9)
                Button { game.pause() } label: {
                    HStack(spacing: 6) { ForEach(0..<2, id: \.self) { _ in Rectangle().frame(width: 6.5, height: 24) } }.frame(width: 44, height: 44, alignment: .topTrailing).padding(.top, 6)
                }
                .buttonStyle(Press()).accessibilityLabel("Pause")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.top, 4)
    }
    private func gauge(_ title: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 7) {
            Text(title).font(.plain(14))
            Meter(value: value, color: color, height: 9).frame(width: 62)
        }
        .accessibilityElement().accessibilityLabel(title).accessibilityValue("\(Int(value * 100)) percent")
    }
}

/// One step with each foot shows that the camera sees them, and starts the song.
struct CheckView: View {
    let game: Game
    @State private var light = false
    @State private var d = Director.shared
    private let p = Profile.shared
    var body: some View {
        let s = p.save.settings, look = game.plan.song.world.look, both = game.checked == [true, true]
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                Word("Back") { d.quit() }
                Spacer(minLength: 0)
                if s.side == .rear, game.camera.hasLight {
                    Word("Light", strong: light, line: light) {
                        light.toggle()
                        game.camera.setLight(light)
                    }
                }
                if s.side == .rear {
                    Word(s.wide ? "Closer" : "See more") {
                        p.save.settings.wide.toggle()
                        light = false
                        game.reopen()
                    }
                }
                Word(s.side == .rear ? "Front camera" : "Rear camera") {
                    p.save.settings.side = s.side == .rear ? .front : .rear
                    light = false
                    game.reopen()
                }
            }
            .frame(height: 48).padding(.top, 8)
            // The line between the feet can be dragged.
            Color.clear.contentShape(.rect).padding(.horizontal, -24)
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global).onChanged { if let x = d.show.divider(at: Float($0.location.x)) { game.camera.setDivider(Double(x)) } })
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(both ? "Both feet are there" : game.checked[0] ? "Now your right foot" : game.checked[1] ? "Now your left foot" : "One foot on each side").title(29)
                Text(advice(s, both)).lineLimit(3).frame(minHeight: 46, alignment: .topLeading).padding(.top, 5)
                HStack(spacing: 20) {
                    Text("Left \(game.seen[0])").foregroundStyle(look.words(.left))
                    Text("Right \(game.seen[1])").foregroundStyle(look.words(.right))
                    Spacer(minLength: 0)
                    Word(["Low sensitivity", "Normal sensitivity", "High sensitivity"][[.low, .normal, .high].firstIndex(of: s.sensitivity) ?? 1], line: true) {
                        p.save.settings.sensitivity = s.sensitivity == .low ? .normal : s.sensitivity == .normal ? .high : .low
                        game.reopen()
                    }
                }
                .font(.strong(17)).monospacedDigit().padding(.top, 4).padding(.bottom, 8)
                MainButton("Start", filled: both) { game.begin() }
            }
            .padding(.top, 14).begins(.check)
        }
        .padding(.horizontal, 24).padding(.bottom, 14)
    }
    private func advice(_ s: Save.Settings, _ both: Bool) -> String {
        if game.dark { return "It is too dark to see your feet. Turn on a light." }
        if game.shaky { return "Hold the phone a little steadier." }
        if both { return "Here comes the song." }
        if game.checked.contains(true) { return "Lift it, stomp, slide it or tap your toes. If the wrong side turns to color, drag the line between your feet." }
        return s.side == .rear ? "Hold the phone above your feet, screen up. Then move one of them." : "Lean the phone against something on the floor and step back until you see both feet. Then move one of them."
    }
}

/// A page of plain paper over the game.
struct Page<Content: View>: View {
    var paper: Color
    var strength = 1.0
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }.padding(.horizontal, 24).frame(maxWidth: .infinity, maxHeight: .infinity).background { paper.opacity(strength).ignoresSafeArea() }
    }
}
struct PauseView: View {
    let game: Game
    var body: some View {
        Page(paper: game.plan.song.world.look.sheet, strength: 0.93) {
            Text("Paused").title(48).frame(maxWidth: .infinity, alignment: .leading)
            Text("\(game.plan.song.title), \(Int((game.progress * 100).rounded()))% done").padding(.bottom, 14)
            MainButton("Keep going") { game.resume() }
            HStack(spacing: 12) {
                MainButton("Start over", filled: false) { Director.shared.again() }
                MainButton("Leave", filled: false) { Director.shared.quit() }
            }
        }
    }
}
struct Trouble: View {
    let game: Game
    var text: String
    var body: some View {
        Page(paper: game.plan.song.world.look.sheet) {
            Text(game.plan.input == .feet ? "No camera" : "This song won’t play").title(42).frame(maxWidth: .infinity, alignment: .leading)
            Text(text).padding(.bottom, 14)
            if game.plan.input == .feet {
                MainButton("Play with my fingers") {
                    var p = game.plan
                    p.input = .fingers
                    Director.shared.swap(p)
                }
                MainButton("Open Settings", filled: false) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            }
            Word("Back", strong: true, line: true) { Director.shared.quit() }
        }
    }
}
