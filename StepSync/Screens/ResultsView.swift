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
    private let small = UIScreen.main.bounds.height < 700

    private var title: String { !o.passed ? "Failed" : o.full ? "Not one missed" : ["Warming up", "Good start", "Well stepped", "On the beat"][o.stars] }
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 18) {
                ScrollView { panel.padding(5) }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize).padding(-5).fixedSize(horizontal: false, vertical: !small)
                buttons
            }
            .padding(.horizontal, 24).padding(.top, small ? 10 : 46).padding(.bottom, 4).based()
        }
        .task { await celebrate() }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("\(o.plan.song.title), \(o.plan.level.title.lowercased())").foregroundStyle(Color.soft).lineLimit(1)
                Spacer(minLength: 0)
                Stars(count: shown, size: 22)
            }
            HStack(alignment: .center, spacing: 18) {
                Text(o.rank).font(.big(64)).foregroundStyle(Color.gold).shadow(color: Color(hex: 0xb85a10), radius: 0, y: 5).outlined(.edge, 3, drop: 4).padding(.leading, 4).accessibilityLabel("Rank \(o.rank)")
                VStack(alignment: .leading, spacing: 7) {
                    Text(title).font(.text(28)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(score.formatted()).font(.big(24)).contentTransition(.numericText(value: Double(score))).lineLimit(1).minimumScaleFactor(0.5)
                    if gain.record, o.score > 0 { Text("New best").foregroundStyle(Color.gold) }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 12)
            HStack(spacing: 10) {
                ForEach(Judgement.allCases, id: \.self) { j in
                    VStack(spacing: 2) {
                        Text("\(o.counts[j.rawValue])").font(.big(15)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(j.title).font(.text(18)).foregroundStyle([Color.gold, .white, .white, .bad][j.rawValue]).lineLimit(1)
                    }
                    .padding(.vertical, 9).frame(maxWidth: .infinity).background(Color.low).accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 16)
            Text((o.passed ? "" : "You made it through \(Int((o.reached * 100).rounded()))% of the song. ") + "\(Int((o.accuracy * 100).rounded()))% on time, \(o.combo) in a row, \(o.steps) steps.\(hint)").padding(.top, 10)
            HStack(spacing: 12) {
                Text("Level \(p.level)")
                Meter(value: bars ? p.progress : before, height: 12)
                Text("+\(gain.xp) XP").foregroundStyle(Color.gold)
            }
            .padding(.top, 10)
            if !news.isEmpty { Text(news.joined(separator: " ")).foregroundStyle(Color.gold).padding(.top, 6) }
        }
        .padding(.horizontal, 16).padding(.vertical, 16).plate()
    }
    @ViewBuilder private var buttons: some View {
        let next = upcoming
        if let next { MainButton("Next stage") { d.proceed(); d.propose(next) } } else { MainButton("Again", size: 22) { d.again() } }
        HStack(spacing: 16) {
            if next != nil { MainButton("Again", .violet, size: 14, height: 54) { d.again() } }
            if let image { ShareLink(item: image, preview: SharePreview("\(o.score.formatted()) in Step Sync", image: image)) { Text("Share").font(.big(14)) }.buttonStyle(Key(kind: .violet, height: 54)) } else { MainButton("Share", .violet, size: 14, height: 54) {}.disabled(true) }
            MainButton("Done", .violet, size: 14, height: 54) { d.proceed() }
        }
    }
    private func celebrate() async {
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
        // By now the giant stands in front of its street.
        try? await Task.sleep(for: .milliseconds(900))
        let r = ImageRenderer(content: ShareCard(o: o, street: d.snapshot().map { Image(uiImage: $0) }))
        r.scale = 3
        if let u = r.uiImage { image = Image(uiImage: u) }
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

/// The picture to share: the giant in its street, and how it went.
struct ShareCard: View {
    var o: Outcome
    var street: Image?
    var body: some View {
        ZStack {
            Color.night
            if let street { street.interpolation(.none).resizable().scaledToFill().frame(width: 360, height: 640) }
            VStack(alignment: .leading, spacing: 0) {
                Logo(size: 30)
                Spacer()
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        Cover(song: o.plan.song, size: 60)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(o.plan.song.title).font(.text(26)).lineLimit(2).minimumScaleFactor(0.7)
                            Text("\(o.plan.song.artist), \(o.plan.level.title.lowercased())").font(.text(18)).foregroundStyle(Color.soft).lineLimit(1)
                        }
                    }
                    HStack(spacing: 18) {
                        Text(o.rank).font(.big(56)).foregroundStyle(Color.gold).shadow(color: Color(hex: 0xb85a10), radius: 0, y: 5)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(o.score.formatted()).font(.big(24))
                            Text("\(Int((o.accuracy * 100).rounded()))% on time, \(o.combo) in a row").font(.text(18))
                        }
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).plate()
            }
            .padding(24).padding(.vertical, 6)
        }
        .foregroundStyle(.white).frame(width: 360, height: 640).clipped()
    }
}
