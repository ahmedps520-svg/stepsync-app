import SwiftUI

struct ResultsView: View {
    var o: Outcome
    var gain: Profile.Gain
    @State private var d = Director.shared
    @State private var shown = 0  // stars that have landed
    @State private var score = 0
    @State private var bar = false
    @State private var image: Image?
    private let p = Profile.shared

    private var title: String {
        if !o.passed { return "SO CLOSE" }
        return o.full ? "FULL COMBO!" : ["NICE TRY", "GOOD JOB", "AMAZING", "LEGENDARY"][o.stars]
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(title).font(.wide(36)).foregroundStyle(.sync).glow(.white, 8).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 18)
                VStack(spacing: 1) {
                    Text(o.plan.song.title).font(.title3.weight(.heavy)).foregroundStyle(.white)
                    Text("\(o.plan.song.artist) · \(o.plan.level.title)").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                }
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        let on = i < shown
                        Image(systemName: "star.fill").font(.system(size: i == 1 ? 74 : 56, weight: .black)).foregroundStyle(on ? AnyShapeStyle(LinearGradient(colors: [.white, .gold, .orange], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(.white.opacity(0.15)))
                            .shadow(color: on ? .gold.opacity(0.9) : .clear, radius: 18).scaleEffect(on ? 1 : 0.8).rotationEffect(.degrees(on ? 0 : -25)).offset(y: i == 1 ? -8 : 4)
                    }
                }
                .accessibilityElement().accessibilityLabel("\(o.stars) of 3 stars")
                VStack(spacing: 0) {
                    Text(score.formatted()).font(.wide(50)).monospacedDigit().foregroundStyle(.white).contentTransition(.numericText(value: Double(score))).lineLimit(1).minimumScaleFactor(0.5)
                    if gain.record, o.score > 0 { Text("NEW RECORD").font(.wide(13, .heavy)).foregroundStyle(Color.gold) }
                }
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        number("Accuracy", "\(Int((o.accuracy * 100).rounded()))%")
                        number("Best combo", "\(o.combo)")
                        number("Steps", "\(o.steps)")
                    }
                    HStack(spacing: 4) {
                        ForEach(Judgement.allCases, id: \.self) { j in
                            VStack(spacing: 1) {
                                Text("\(o.counts[j.rawValue])").font(.wide(17)).foregroundStyle([Color.gold, .mint, .leftFoot, Color(red: 1, green: 0.45, blue: 0.45)][j.rawValue])
                                Text(j.title.capitalized).font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.7))
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    if abs(o.late) > 0.045, o.counts[3] < o.counts.reduce(0, +) { Text(o.late > 0 ? "You were a little late most of the time." : "You were a little early most of the time.").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75)) }
                }
                .padding(16).panel(26)
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("Level \(p.level)").font(.wide(15))
                        Spacer()
                        Text("+\(gain.xp) XP").font(.wide(15)).foregroundStyle(Color.gold)
                    }
                    Meter(value: bar ? p.progress : Profile.level(gain.from) == p.level ? Double(gain.from - Profile.needed(for: p.level)) / Double(Profile.needed(for: p.level + 1) - Profile.needed(for: p.level)) : 0, height: 11)
                    if Profile.level(gain.from) < p.level { line("arrow.up.circle.fill", "Level up! You are level \(p.level) now", .mint) }
                    if let s = gain.streak { line("flame.fill", s == 1 ? "First song today" : "\(s) days in a row", .orange) }
                    ForEach(gain.missions, id: \.self) { line("checkmark.seal.fill", $0, .mint) }
                    ForEach(gain.unlocked, id: \.self) { line("shoe.2.fill", "New shoes: \(Skins.named($0).title)", .rightFoot) }
                }
                .foregroundStyle(.white).padding(16).panel(26)
                VStack(spacing: 10) {
                    if let next = upcoming { BigButton(title: "NEXT STAGE", symbol: "forward.fill") { d.proceed(); d.chosen = next } }
                    HStack(spacing: 10) {
                        BigButton(title: "AGAIN", symbol: "arrow.counterclockwise", style: upcoming == nil ? AnyShapeStyle(.sync) : AnyShapeStyle(.white.opacity(0.16))) { d.again() }
                        BigButton(title: "DONE", style: AnyShapeStyle(.white.opacity(0.1))) { d.proceed() }
                    }
                    if let image { ShareLink(item: image, preview: SharePreview("\(o.score.formatted()) in Step Sync", image: image)) { Label("Share", systemImage: "square.and.arrow.up").font(.headline.weight(.bold)).foregroundStyle(.white).frame(minHeight: 46) } }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .task {
            withAnimation(.easeOut(duration: 1.1)) { score = o.score }
            for i in 0..<o.stars {
                try? await Task.sleep(for: .milliseconds(i == 0 ? 350 : 380))
                withAnimation(.spring(duration: 0.4, bounce: 0.6)) { shown = i + 1 }
                Player.shared.effect(.star, volume: 0.9)
                Haptics.hit(.perfect)
                d.show.confetti(24)
            }
            withAnimation(.easeInOut(duration: 0.8)) { bar = true }
            if Profile.level(gain.from) < p.level {
                try? await Task.sleep(for: .milliseconds(500))
                Player.shared.effect(.level)
                Haptics.success()
            }
            let r = ImageRenderer(content: ShareCard(o: o))
            r.scale = 3
            if let u = r.uiImage { image = Image(uiImage: u) }
        }
    }
    private var upcoming: Plan? {
        guard let stage = o.plan.stage, o.passed, o.stars > 0, let next = Tour.next(p.save), next != stage, let song = Library.shared.song(next.song) else { return nil }
        return Plan(song: song, level: next.level, input: o.plan.input, stage: next)
    }
    private func number(_ title: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.wide(21)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
    }
    private func line(_ symbol: String, _ text: String, _ color: Color) -> some View {
        Label { Text(text).font(.subheadline.weight(.bold)) } icon: { Image(systemName: symbol).foregroundStyle(color) }
    }
}

struct ShareCard: View {
    var o: Outcome
    var body: some View {
        let look = o.plan.song.world.look
        VStack(spacing: 14) {
            Text("STEP SYNC").font(.wide(28)).foregroundStyle(.white)
            Cover(song: o.plan.song, size: 150)
            VStack(spacing: 2) {
                Text(o.plan.song.title).font(.wide(20)).multilineTextAlignment(.center)
                Text(o.plan.song.artist).font(.subheadline.weight(.semibold)).opacity(0.8)
            }
            Stars(count: o.stars, size: 34)
            Text(o.score.formatted()).font(.wide(42))
            Text("\(Int((o.accuracy * 100).rounded()))% · \(o.combo) combo · \(o.steps) steps").font(.subheadline.weight(.bold))
        }
        .foregroundStyle(.white).padding(28).frame(width: 340, height: 480)
        .background(LinearGradient(colors: [Color(look.middle * 1.6), Color(look.low), Color(look.accent * 0.5)], startPoint: .top, endPoint: .bottom))
    }
}
