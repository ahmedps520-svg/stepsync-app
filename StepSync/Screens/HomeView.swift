import SwiftUI

struct HomeView: View {
    @State private var d = Director.shared
    @State private var profile = Profile.shared
    @State private var store = Store.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { d.sheet = .missions } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle().stroke(.white.opacity(0.16), lineWidth: 4)
                            Circle().trim(from: 0, to: profile.progress).stroke(.sync, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                            Text("\(profile.level)").font(.wide(15)).foregroundStyle(.white)
                        }
                        .frame(width: 42, height: 42)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Level \(profile.level)").font(.wide(12, .heavy)).foregroundStyle(.white)
                            Text("\(profile.missions.filter { profile.save.claimed.contains($0.id) }.count) of 3 missions").font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .padding(.leading, 6).padding(.trailing, 14).padding(.vertical, 6).panel(28)
                }
                .buttonStyle(Press())
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Image(systemName: "flame.fill").foregroundStyle(profile.playedToday ? Color.orange : .white.opacity(0.4))
                    Text("\(profile.streak)").font(.wide(15)).foregroundStyle(.white)
                }
                .padding(.horizontal, 14).frame(height: 46).panel(23)
                .accessibilityElement().accessibilityLabel("Streak of \(profile.streak) days")
                RoundButton(symbol: "gearshape.fill", label: "Settings") { d.sheet = .settings }
            }
            .padding(.horizontal, 16).padding(.top, 6)

            VStack(spacing: -8) {
                Text("STEP").foregroundStyle(.white)
                Text("SYNC").foregroundStyle(.sync)
            }
            .font(.wide(66)).tracking(-2).glow(Color(red: 0.55, green: 0.3, blue: 1), 26).shadow(color: .black.opacity(0.5), radius: 2, y: 3)
            .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 20).padding(.top, 22)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)

            if let tune = d.tune {
                HStack(spacing: 7) {
                    Image(systemName: "waveform").symbolEffect(.variableColor.iterative)
                    Text("\(tune.title) · \(tune.artist)").lineLimit(1)
                }
                .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85)).padding(.horizontal, 14).padding(.vertical, 7).panel(16, strength: 0.3).padding(.top, 10)
            }
            Spacer(minLength: 0)

            VStack(spacing: 11) {
                if let stage = Tour.next(profile.save), let song = Library.shared.song(stage.song) {
                    BigButton(title: profile.save.songs == 0 ? "PLAY" : "CONTINUE", symbol: "play.fill") {
                        d.chosen = Plan(song: song, level: stage.level, input: profile.save.settings.input, stage: stage, first: !profile.save.learned)
                    }
                }
                HStack(spacing: 11) {
                    Tile(title: "World Tour", text: "\(profile.save.tour.values.reduce(0, +)) stars", symbol: "map.fill", color: .leftFoot) { d.go(.tour) }
                    Tile(title: "My Music", text: Library.shared.own.isEmpty ? "Play your own songs" : "\(Library.shared.own.count) of your songs", symbol: "square.and.arrow.down.fill", color: .rightFoot) { d.go(.mine) }
                }
                HStack(spacing: 11) {
                    Small(title: "Songs", symbol: "music.note.list") { d.go(.songs) }
                    Small(title: "Daily", symbol: profile.save.daily == nil ? "calendar" : "checkmark.seal.fill", dot: profile.save.daily == nil) { if let p = Daily.plan() { d.chosen = p } }
                    Small(title: "Shoes", symbol: "shoe.2.fill") { d.go(.locker) }
                    if !store.unlimited { Small(title: "Pro", symbol: "crown.fill", color: .gold) { d.sheet = .pro } }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
        }
    }

    struct Tile: View {
        var title: String
        var text: String
        var symbol: String
        var color: Color
        var action: () -> Void
        var body: some View {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: symbol).font(.system(size: 22, weight: .black)).foregroundStyle(color).glow(color, 8).frame(height: 30)
                    Text(title).font(.wide(15, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    Text(text).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.72)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(14).panel(24)
            }
            .buttonStyle(Press())
        }
    }
    struct Small: View {
        var title: String
        var symbol: String
        var color = Color.white
        var dot = false
        var action: () -> Void
        var body: some View {
            Button(action: action) {
                VStack(spacing: 5) {
                    Image(systemName: symbol).font(.system(size: 18, weight: .bold)).foregroundStyle(color).frame(height: 22)
                        .overlay(alignment: .topTrailing) { if dot { Circle().fill(Color.rightFoot).frame(width: 9, height: 9).offset(x: 6, y: -3) } }
                    Text(title).font(.caption.weight(.bold)).foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 11).panel(20)
            }
            .buttonStyle(Press())
        }
    }
}

/// The same song with the same twist for everyone on a day.
@MainActor
enum Daily {
    static func plan() -> Plan? {
        let p = Profile.shared
        p.newDay()
        var dice = Dice("daily " + p.save.day)
        let songs = Library.shared.bundled.sorted { $0.id < $1.id }
        guard !songs.isEmpty else { return nil }
        return Plan(song: songs[dice.pick(songs.count)], level: p.save.settings.level, input: p.save.settings.input, daily: true)
    }
}

struct MissionsView: View {
    private let p = Profile.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Level \(p.level)").font(.wide(32)).padding(.top, 30)
                Meter(value: p.progress, height: 12)
                Text("\(p.save.xp - Profile.needed(for: p.level)) of \(Profile.needed(for: p.level + 1) - Profile.needed(for: p.level)) XP to level \(p.level + 1)").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                Text("Today’s missions").font(.wide(19)).padding(.top, 12)
                ForEach(p.missions) { m in
                    let done = p.done(m), ready = p.save.claimed.contains(m.id)
                    HStack(spacing: 14) {
                        Image(systemName: ready ? "checkmark.circle.fill" : m.symbol).font(.title2.weight(.bold)).foregroundStyle(ready ? Color.mint : .leftFoot).frame(width: 34)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(m.title).font(.subheadline.weight(.bold))
                            Meter(value: Double(done) / Double(m.amount), height: 6)
                        }
                        Text(ready ? "Done" : "+\(m.xp) XP").font(.footnote.weight(.heavy)).foregroundStyle(ready ? Color.mint : .gold)
                    }
                    .padding(14).background(.white.opacity(0.07), in: .rect(cornerRadius: 18))
                }
                Text("All time").font(.wide(19)).padding(.top, 12)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    number("Steps", p.save.steps.formatted())
                    number("Songs", p.save.songs.formatted())
                    number("Perfect steps", p.save.perfects.formatted())
                    number("Best combo", p.save.combo.formatted())
                    number("Minutes", Int(p.save.seconds / 60).formatted())
                    number("Longest streak", "\(p.save.longest) days")
                }
            }
            .padding(20)
        }
    }
    private func number(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.wide(20)).lineLimit(1).minimumScaleFactor(0.5)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14).background(.white.opacity(0.07), in: .rect(cornerRadius: 18))
    }
}
