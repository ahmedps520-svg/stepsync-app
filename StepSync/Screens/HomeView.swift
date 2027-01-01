import SwiftUI

struct HomeView: View {
    @State private var d = Director.shared
    @State private var profile = Profile.shared
    @State private var store = Store.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 20) {
                Text("Step Sync").font(.strong(21)).tracking(-0.4).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if !store.unlimited { Word("Pro") { d.sheet = .pro } }
                Word("Settings") { d.sheet = .settings }
            }
            .frame(height: 48).padding(.top, 8)
            Spacer(minLength: 120)
            VStack(alignment: .leading, spacing: 0) {
                if let stage = Tour.next(profile.save), let song = Library.shared.song(stage.song) {
                    Text(song.title).title(40).minimumScaleFactor(0.7).lineLimit(2)
                    Text("\(song.artist), \(Int(song.bpm)) BPM").font(.plain(18)).padding(.top, 7)
                    HStack(spacing: 5) {
                        Text("\(stage.world.title), stage \(stage.number + 1). Play with")
                        Word(profile.save.settings.input.words, strong: true, line: true) { profile.save.settings.input = profile.save.settings.input == .feet ? .fingers : .feet }
                    }
                    .lineLimit(1).minimumScaleFactor(0.8).padding(.top, 2)
                    MainButton("Play") { d.play(Plan(song: song, level: stage.level, input: profile.save.settings.input, stage: stage, first: !profile.save.learned)) }.padding(.top, 8)
                }
                HStack {
                    Word("Tour", strong: true) { d.go(.tour) }
                    Spacer()
                    Word("Songs", strong: true) { d.go(.songs) }
                    Spacer()
                    Word("My music", strong: true) { d.go(.mine) }
                    Spacer()
                    Word("Shoes", strong: true) { d.go(.locker) }
                }
                .padding(.top, 6).padding(.bottom, 4)
                Rule()
                HStack(alignment: .top, spacing: 14) {
                    fact("Level", "\(profile.level)") { d.sheet = .missions }
                    fact("Missions", "\(profile.missions.filter { profile.save.claimed.contains($0.id) }.count) of 3") { d.sheet = .missions }
                    fact("In a row", profile.streak == 1 ? "1 day" : "\(profile.streak) days") { d.sheet = .missions }
                    fact("Daily song", profile.save.daily.map { $0.formatted() } ?? "New") { if let p = Daily.plan() { d.chosen = p } }
                }
                .padding(.top, 9)
            }
            .begins(.home)
        }
        .padding(.horizontal, 24).padding(.bottom, 8)
    }
    private func fact(_ title: String, _ value: String, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.strong(19)).tracking(-0.3)
                Text(title).font(.plain(14))
            }
            .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(Press())
    }
}

/// The same song for everyone on a day.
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
        let from = Profile.needed(for: p.level), to = Profile.needed(for: p.level + 1)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Level \(p.level)").title(44).padding(.top, 30)
                Meter(value: p.progress, height: 14).padding(.top, 14)
                Text("\(to - p.save.xp) XP to level \(p.level + 1). You are \(p.save.xp - from) XP in.").padding(.top, 8)
                Text("Today").font(.strong(21)).padding(.top, 30).padding(.bottom, 8)
                ForEach(p.missions) { m in
                    let done = p.done(m), ready = p.save.claimed.contains(m.id)
                    Rule().opacity(0.14)
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(m.title).font(.strong(17)).strikethrough(ready).frame(maxWidth: .infinity, alignment: .leading)
                        Text(ready ? "Done" : m.amount == 1 ? "+\(m.xp) XP" : "\(done) of \(m.amount), +\(m.xp) XP")
                    }
                    .padding(.vertical, 13)
                }
                Text("All time").font(.strong(21)).padding(.top, 26).padding(.bottom, 10)
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 16) {
                    number("Steps", p.save.steps.formatted())
                    number("Songs", p.save.songs.formatted())
                    number("Perfect steps", p.save.perfects.formatted())
                    number("Most in a row", p.save.combo.formatted())
                    number("Minutes", Int(p.save.seconds / 60).formatted())
                    number("Longest streak", p.save.longest == 1 ? "1 day" : "\(p.save.longest) days")
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 40)
        }
    }
    private func number(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.strong(28)).tracking(-0.8).lineLimit(1).minimumScaleFactor(0.5)
            Text(title).font(.plain(15))
        }
    }
}
