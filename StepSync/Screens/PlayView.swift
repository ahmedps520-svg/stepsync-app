import SwiftUI

struct PlayView: View {
    let game: Game
    @State private var d = Director.shared
    private var feet: Bool { game.plan.input == .feet }

    var body: some View {
        GeometryReader { g in
            ZStack {
                if !feet { TouchPad(game: game).ignoresSafeArea() }
                if feet, game.phase != .loading, game.phase != .check, game.phase != .over, !d.robot {
                    FeetPreview(game: game)
                        .frame(height: g.size.height * 0.27 + g.safeAreaInsets.bottom)
                        .clipShape(.rect(topLeadingRadius: 30, topTrailingRadius: 30))
                        .overlay(alignment: .top) { UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30).strokeBorder(.sync, lineWidth: 2.5) }
                        .frame(maxHeight: .infinity, alignment: .bottom).ignoresSafeArea(edges: .bottom)
                        .transition(.move(edge: .bottom))
                }
                if game.phase == .playing || game.phase == .over || game.phase == .paused {
                    Hud(game: game).allowsHitTesting(game.phase == .playing)
                    verdicts(g.size)
                }
                if let b = game.banner, game.phase == .playing { banner(b).id(b.kind == .shuffle ? 0 : b.id).position(x: g.size.width / 2, y: g.size.height * 0.33).allowsHitTesting(false) }
                if let n = game.count {
                    Text("\(n)").font(.wide(130)).foregroundStyle(.white).glow(.leftFoot, 30).id(n).transition(.asymmetric(insertion: .scale(scale: 1.8).combined(with: .opacity), removal: .scale(scale: 0.6).combined(with: .opacity)))
                        .position(x: g.size.width / 2, y: g.size.height * 0.36).allowsHitTesting(false)
                }
                if game.phase == .counting, game.plan.first { lesson.position(x: g.size.width / 2, y: g.size.height * 0.56).allowsHitTesting(false) }
                if game.phase == .check { CheckView(game: game).transition(.opacity) }
                if game.phase == .paused { PauseView(game: game).transition(.opacity) }
                if game.phase == .loading, game.problem == nil { ProgressView().controlSize(.large).tint(.white) }
                if game.failed { Text("OUT OF ENERGY").font(.wide(34)).foregroundStyle(.white).glow(.red, 24).transition(.scale(scale: 1.6).combined(with: .opacity)) }
                if game.phase == .over, !game.failed { Text("SONG CLEAR").font(.wide(38)).foregroundStyle(.sync).glow(.white, 12).transition(.scale(scale: 0.4).combined(with: .opacity)) }
                if let problem = game.problem { Trouble(game: game, text: problem) }
            }
            .animation(.spring(duration: 0.35, bounce: 0.3), value: game.phase)
            .animation(.spring(duration: 0.3, bounce: 0.35), value: game.count)
            .animation(.spring(duration: 0.28, bounce: 0.4), value: game.banner?.id)
        }
    }

    private var lesson: some View {
        VStack(spacing: 8) {
            Text(feet ? "Step when a tile reaches its frame" : "Tap when a tile reaches its frame").font(.headline.weight(.heavy))
            Text(feet ? "Lift and land, stomp or slide, any step counts. Long tiles: keep the foot down. Two tiles: both feet." : "Left half for the left foot, right half for the right one. Keep your finger down on long tiles.").font(.subheadline).foregroundStyle(.white.opacity(0.85))
        }
        .multilineTextAlignment(.center).foregroundStyle(.white).padding(18).panel(24, strength: 0.7).padding(.horizontal, 30)
    }

    /// The judgement pops up over the foot it belongs to.
    private func verdicts(_ size: CGSize) -> some View {
        ForEach(Foot.allCases, id: \.self) { foot in
            if let v = game.verdict, v.foot == foot {
                VerdictView(v: v).id(v.id).position(x: size.width * (foot == .left ? 0.27 : 0.73), y: size.height * (feet ? 0.42 : 0.56)).allowsHitTesting(false)
            }
        }
    }
    struct VerdictView: View {
        var v: Game.Verdict
        @State private var out = false
        @State private var gone = false
        private var color: Color {
            switch v.judgement {
            case .perfect: .gold
            case .great: .mint
            case .good: .leftFoot
            default: Color(red: 1, green: 0.45, blue: 0.45)
            }
        }
        var body: some View {
            VStack(spacing: 1) {
                Text(v.title).font(.wide(v.judgement == .perfect ? 21 : 18)).foregroundStyle(color)
                if let h = v.hint { Text(h).font(.wide(11, .heavy)).foregroundStyle(.white) }
            }
            .shadow(color: .black.opacity(0.8), radius: 3, y: 1).glow(color, 9).fixedSize()
            .scaleEffect(out ? 1 : 1.5).offset(y: gone ? -26 : 0).opacity(gone ? 0 : 1)
            .onAppear {
                withAnimation(.spring(duration: 0.16, bounce: 0.5)) { out = true }
                withAnimation(.easeIn(duration: 0.28).delay(0.34)) { gone = true }
            }
        }
    }
    private func banner(_ b: Game.Banner) -> some View {
        let color: Color = switch b.kind {
        case .fever: .gold
        case .freeze: .leftFoot
        case .shuffle: .gold
        case .good: .mint
        case .bad: Color(red: 1, green: 0.4, blue: 0.4)
        case .drop: .white
        }
        return VStack(spacing: 2) {
            Text(b.title).font(.wide(b.kind == .shuffle ? 54 : 46)).foregroundStyle(color).contentTransition(.numericText())
            if let t = b.text { Text(t).font(.wide(14, .heavy)).foregroundStyle(.white) }
        }
        .lineLimit(1).minimumScaleFactor(0.5).shadow(color: .black.opacity(0.7), radius: 4, y: 2).glow(color, 20).padding(.horizontal, 20)
        .transition(.asymmetric(insertion: .scale(scale: 1.9).combined(with: .opacity), removal: .scale(scale: 0.8).combined(with: .opacity)))
    }
}

/// Points, combo, fever and how much of the song is left.
struct Hud: View {
    let game: Game
    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.score.formatted()).font(.wide(30)).monospacedDigit().foregroundStyle(.white).contentTransition(.numericText(value: Double(game.score))).animation(.snappy(duration: 0.18), value: game.score)
                    Text(game.plan.song.title).font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
                .shadow(color: .black.opacity(0.6), radius: 4)
                Spacer(minLength: 0)
                if game.multiplier > 1 {
                    Text("×\(game.multiplier)").font(.wide(21)).foregroundStyle(Color.ink).padding(.horizontal, 11).padding(.vertical, 5).background(game.isFever ? Color.gold : .white, in: .capsule).glow(game.isFever ? .gold : .white, 10)
                        .id(game.multiplier).transition(.scale(scale: 1.7).combined(with: .opacity))
                }
                RoundButton(symbol: "pause.fill", label: "Pause", size: 44) { game.pause() }
            }
            Meter(value: game.progress, style: AnyShapeStyle(.white), height: 4)
            HStack(spacing: 9) {
                Image(systemName: "bolt.fill").font(.system(size: 15, weight: .black)).foregroundStyle(game.isFever ? Color.gold : .white.opacity(0.85))
                Meter(value: game.charge, style: game.isFever ? AnyShapeStyle(LinearGradient(colors: [.gold, .orange, .rightFoot], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(.sync), height: 10)
                    .shadow(color: game.isFever ? .gold : .clear, radius: 8).animation(.smooth(duration: 0.2), value: game.charge)
                if game.plan.canFail {
                    Image(systemName: "heart.fill").font(.system(size: 14, weight: .black)).foregroundStyle(game.energy < 0.3 ? .red : .mint)
                    Meter(value: game.energy, style: AnyShapeStyle(game.energy < 0.3 ? Color.red : .mint), height: 10).frame(width: 90).animation(.smooth(duration: 0.2), value: game.energy)
                }
            }
            if game.combo >= 5 {
                VStack(spacing: -3) {
                    Text("\(game.combo)").font(.wide(44)).monospacedDigit().foregroundStyle(.white).id(game.combo / 10).transition(.scale(scale: 1.4))
                    Text("COMBO").font(.wide(11, .heavy)).foregroundStyle(.white.opacity(0.85))
                }
                .glow(game.isFever ? .gold : Color(red: 0.5, green: 0.35, blue: 1), 12).padding(.top, 4).allowsHitTesting(false)
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.top, 6)
        .animation(.spring(duration: 0.22, bounce: 0.5), value: game.multiplier)
    }
}

/// One step with each foot shows that the camera sees them, and starts the song.
struct CheckView: View {
    let game: Game
    @State private var light = false
    @State private var help = false
    private let p = Profile.shared
    var body: some View {
        let s = p.save.settings
        ZStack {
            FeetPreview(game: game).ignoresSafeArea()
            LinearGradient(stops: [.init(color: .black.opacity(0.75), location: 0), .init(color: .clear, location: 0.34), .init(color: .clear, location: 0.6), .init(color: .black.opacity(0.85), location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 12) {
                HStack {
                    RoundButton(symbol: "xmark", label: "Close") { Director.shared.quit() }
                    Spacer()
                    if s.side == .rear, game.camera.hasLight { RoundButton(symbol: light ? "flashlight.on.fill" : "flashlight.off.fill", label: "Light") { light.toggle(); game.camera.setLight(light) } }
                    if s.side == .rear { RoundButton(symbol: s.wide ? "plus.magnifyingglass" : "minus.magnifyingglass", label: s.wide ? "Closer" : "See more") { p.save.settings.wide.toggle(); game.reopen() } }
                    RoundButton(symbol: "arrow.triangle.2.circlepath.camera.fill", label: "Other camera") { p.save.settings.side = s.side == .rear ? .front : .rear; light = false; game.reopen() }
                    RoundButton(symbol: "questionmark", label: "Help") { withAnimation { help.toggle() } }
                }
                Text(game.checked == [true, true] ? "Here we go!" : game.checked[0] ? "Now your right foot" : game.checked[1] ? "Now your left foot" : "Lift each foot once").font(.wide(25)).foregroundStyle(.white).multilineTextAlignment(.center).contentTransition(.opacity).animation(.snappy, value: game.checked)
                Text(s.side == .rear ? "Hold your iPhone flat above your feet, one foot on each side of the line." : "Lean your iPhone against something on the floor and step back until you see both feet.").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.9)).multilineTextAlignment(.center)
                if game.dark { warning("It is too dark to see your feet. Turn on a light.", "lightbulb.slash.fill") } else if game.shaky { warning("Hold the phone a little steadier.", "iphone.radiowaves.left.and.right") }
                if help {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Any step works: lift, stomp, slide or tap.")
                        Text("Tiny taps are easy to miss. Floors with a pattern work better than plain ones.")
                        Text("If the wrong side lights up, move so the line runs between your feet.")
                        Picker("Sensitivity", selection: Binding { p.save.settings.sensitivity } set: { p.save.settings.sensitivity = $0; game.reopen() }) {
                            Text("Calm").tag(Motion.Sensitivity.low)
                            Text("Normal").tag(Motion.Sensitivity.normal)
                            Text("Sensitive").tag(Motion.Sensitivity.high)
                        }
                        .pickerStyle(.segmented)
                    }
                    .font(.footnote.weight(.medium)).foregroundStyle(.white).padding(16).panel(22, strength: 0.75)
                }
                Spacer()
                HStack(spacing: 14) { foot(0, "LEFT", .leftFoot); foot(1, "RIGHT", .rightFoot) }
                Button("Start without checking") { game.begin() }.font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.85)).frame(minHeight: 44)
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
        }
    }
    private func warning(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.footnote.weight(.bold)).foregroundStyle(Color.ink).padding(.horizontal, 14).padding(.vertical, 9).background(Color.gold, in: .capsule)
    }
    private func foot(_ i: Int, _ title: String, _ color: Color) -> some View {
        let done = game.checked[i]
        return HStack(spacing: 9) {
            Image(systemName: done ? "checkmark.circle.fill" : "shoe.fill").font(.title2.weight(.black))
            Text(title).font(.wide(15))
        }
        .foregroundStyle(done ? Color.ink : .white).frame(maxWidth: .infinity, minHeight: 62).background { if done { RoundedRectangle(cornerRadius: 22).fill(color).glow(color) } else { Color.clear.panel(22) } }
        .scaleEffect(done ? 1.03 : 1).animation(.spring(duration: 0.3, bounce: 0.5), value: done)
        .accessibilityElement().accessibilityLabel("\(title) foot, \(done ? "seen" : "not seen yet")")
    }
}

struct PauseView: View {
    let game: Game
    var body: some View {
        VStack(spacing: 14) {
            Text("PAUSED").font(.wide(38)).foregroundStyle(.white)
            Text(game.plan.song.title).font(.headline).foregroundStyle(.white.opacity(0.8)).padding(.bottom, 8)
            BigButton(title: "KEEP GOING", symbol: "play.fill") { game.resume() }
            BigButton(title: "RESTART", symbol: "arrow.counterclockwise", style: AnyShapeStyle(.white.opacity(0.16))) { Director.shared.again() }
            BigButton(title: "LEAVE", symbol: "xmark", style: AnyShapeStyle(.white.opacity(0.08))) { Director.shared.quit() }
        }
        .padding(24).panel(34, strength: 0.7).padding(.horizontal, 26)
    }
}

struct Trouble: View {
    let game: Game
    var text: String
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 36)).foregroundStyle(Color.gold)
            Text(text).font(.headline).foregroundStyle(.white).multilineTextAlignment(.center)
            if game.plan.input == .feet {
                BigButton(title: "PLAY WITH FINGERS", symbol: "hand.tap.fill") {
                    var p = game.plan
                    p.input = .fingers
                    Director.shared.swap(p)
                }
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.font(.headline).foregroundStyle(.white).frame(minHeight: 44)
            }
            Button("Back") { Director.shared.quit() }.font(.headline).foregroundStyle(.white.opacity(0.8)).frame(minHeight: 44)
        }
        .padding(24).panel(34, strength: 0.8).padding(.horizontal, 24)
    }
}
