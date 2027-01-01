import SwiftUI

struct ResultsView: View {
    var o: Outcome
    var gain: Profile.Gain
    @State private var d = Director.shared
    @State private var shown = 0  // stars that have landed
    @State private var score = 0
    @State private var bars = false
    @State private var image: Image?
    private let p = Profile.shared

    private var title: String { !o.passed ? "So close" : o.full ? "Not one miss" : ["Warmed up", "Good steps", "Great steps", "On the beat"][o.stars] }
    var body: some View {
        let look = o.plan.song.world.look, most = max(1, o.counts.max() ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).title(44).frame(maxWidth: 230, minHeight: 88, alignment: .bottomLeading)
                    Text(o.plan.song.title).font(.strong(18)).lineLimit(1).frame(maxWidth: 240, alignment: .leading).padding(.top, 10)
                    Text("\(o.plan.song.artist), \(o.plan.level.title.lowercased())").lineLimit(1).frame(maxWidth: 240, alignment: .leading)
                    Text(score.formatted()).font(.strong(70)).tracking(-3).monospacedDigit().contentTransition(.numericText(value: Double(score))).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: 270, alignment: .leading).padding(.top, 8)
                    HStack(spacing: 12) {
                        Stars(count: shown, size: 24)
                        if gain.record, o.score > 0 { Text("New best").font(.strong(18)) }
                    }
                    .accessibilityElement().accessibilityLabel("\(o.stars) of 3 stars\(gain.record ? ", new best" : "")")
                    VStack(spacing: 0) {
                        ForEach(Judgement.allCases, id: \.self) { j in
                            HStack(spacing: 10) {
                                Text(j.title).frame(width: 66, alignment: .leading)
                                GeometryReader { g in
                                    RoundedRectangle(cornerRadius: 3).fill([Color(look.left), Color(look.right), .ink, .ink.opacity(0.25)][j.rawValue]).frame(width: bars ? max(3, g.size.width * CGFloat(o.counts[j.rawValue]) / CGFloat(most)) : 0)
                                }
                                .frame(height: 14)
                                Text("\(o.counts[j.rawValue])").font(.strong(17)).monospacedDigit().frame(width: 40, alignment: .trailing)
                            }
                            .frame(height: 27).accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 12)
                    Text("\(Int((o.accuracy * 100).rounded()))% on time, \(o.combo) in a row, \(o.steps) steps.\(hint)").padding(.top, 10)
                    Rule().padding(.vertical, 12)
                    HStack(spacing: 12) {
                        Text("Level \(p.level)").font(.strong(17))
                        Meter(value: bars ? p.progress : before, height: 10)
                        Text("+\(gain.xp) XP").font(.strong(17))
                    }
                    if !news.isEmpty { Text(news.joined(separator: " ")).padding(.top, 6) }
                }
                .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
            // On a small iPhone the last lines fade out above the buttons.
            .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 24) } }
            VStack(spacing: 4) {
                if let next = upcoming { MainButton("Next stage") { d.proceed(); d.propose(next) } } else { MainButton("Play again") { d.again() } }
                HStack {
                    if upcoming != nil { Word("Play again", strong: true) { d.again() }; Spacer() }
                    if let image { ShareLink(item: image, preview: SharePreview("\(o.score.formatted()) in Step Sync", image: image)) { Text("Share").font(.strong(17)).frame(minHeight: 44) }.buttonStyle(Press()) } else { Text("Share").font(.strong(17)).frame(minHeight: 44).opacity(0.3) }
                    Spacer()
                    Word("Done", strong: true) { d.proceed() }
                }
                .padding(.horizontal, upcoming == nil ? 60 : 8)
            }
            .padding(.horizontal, 24).padding(.bottom, 8)
        }
        .task {
            withAnimation(.easeOut(duration: 0.8)) { score = o.score }
            withAnimation(.easeOut(duration: 0.7).delay(0.15)) { bars = true }
            for i in 0..<o.stars {
                try? await Task.sleep(for: .milliseconds(i == 0 ? 350 : 300))
                shown = i + 1
                Player.shared.effect(.star, volume: 0.9)
                Haptics.hit(.perfect)
            }
            if Profile.level(gain.from) < p.level {
                try? await Task.sleep(for: .milliseconds(400))
                Player.shared.effect(.level)
                Haptics.success()
                d.show.scatter(16)
            }
            let r = ImageRenderer(content: ShareCard(o: o))
            r.scale = 3
            if let u = r.uiImage { image = Image(uiImage: u) }
        }
    }
    private var hint: String { abs(o.late) > 0.045 && o.counts[3] < o.counts.reduce(0, +) ? " Mostly a little \(o.late > 0 ? "late" : "early")." : "" }
    private var before: Double {
        guard Profile.level(gain.from) == p.level else { return 0 }
        let a = Profile.needed(for: p.level), b = Profile.needed(for: p.level + 1)
        return Double(gain.from - a) / Double(b - a)
    }
    private var news: [String] {
        var all: [String] = []
        if Profile.level(gain.from) < p.level { all.append("You are level \(p.level) now.") }
        all += gain.unlocked.map { "New shoes: \(Shoes.named($0).title)." }
        if let s = gain.streak { all.append(s == 1 ? "First song today." : "\(s) days in a row.") }
        return all + gain.missions.map { "Mission done: \($0.prefix(1).lowercased() + $0.dropFirst())." }
    }
    private var upcoming: Plan? {
        guard let stage = o.plan.stage, o.passed, o.stars > 0, let next = Tour.next(p.save), next != stage, let song = Library.shared.song(next.song) else { return nil }
        return Plan(song: song, level: next.level, input: o.plan.input, stage: next)
    }
}

struct ShareCard: View {
    var o: Outcome
    var body: some View {
        let look = o.plan.song.world.look
        ZStack(alignment: .topLeading) {
            look.sheet
            Sole(id: Profile.shared.sneaker.id, width: 128, foot: .right).foregroundStyle(Color(look.right)).rotationEffect(.degrees(10)).offset(x: 214, y: 84)
            Sole(id: Profile.shared.sneaker.id, width: 128).foregroundStyle(Color(look.left)).rotationEffect(.degrees(-8)).offset(x: 72, y: -150)
            VStack(alignment: .leading, spacing: 0) {
                Text("Step Sync").font(.strong(20))
                Spacer()
                Text(o.score.formatted()).font(.strong(64)).tracking(-3)
                Stars(count: o.stars, size: 24).padding(.bottom, 12)
                Text(o.plan.song.title).font(.strong(20)).lineLimit(2)
                Text("\(o.plan.song.artist), \(o.plan.level.title.lowercased()), \(Int((o.accuracy * 100).rounded()))% on time").font(.plain(16))
            }
            .padding(24)
        }
        .foregroundStyle(Color.ink).frame(width: 360, height: 480).clipped()
    }
}
