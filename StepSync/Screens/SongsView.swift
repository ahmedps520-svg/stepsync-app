import SwiftUI

struct SongsView: View {
    @State private var d = Director.shared
    @State private var search = ""
    private let p = Profile.shared

    private func fits(_ s: Song) -> Bool { search.isEmpty || [s.title, s.artist, s.genre, s.world.title].contains { $0.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        let songs = Library.shared.all.filter(fits), own = songs.filter { $0.origin == .own }
        VStack(spacing: 0) {
            Header(title: "Songs")
            HStack(spacing: 18) {
                TextField("Title, artist or style", text: $search).submitLabel(.done).autocorrectionDisabled()
                    .padding(.horizontal, 14).frame(height: 46).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.ink, lineWidth: 2.5))
                if search.isEmpty { Word("Surprise me") { if let s = songs.randomElement() { pick(s) } } } else { Word("Clear") { search = "" } }
            }
            .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 12)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !own.isEmpty { group("My music", own) }
                    ForEach(Tour.worlds) { w in
                        let here = songs.filter { $0.origin == .bundled && $0.world == w }
                        if !here.isEmpty { group(w.title, here) }
                    }
                    if songs.isEmpty { Text("No song with “\(search)”.").padding(.top, 30) }
                }
                .padding(.horizontal, 24).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately).ignoresSafeArea(edges: .bottom)
        }
    }
    private func group(_ title: String, _ songs: [Song]) -> some View {
        Group {
            Text(title).font(.strong(21)).tracking(-0.4).padding(.top, 18).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            ForEach(songs) { s in SongRow(song: s, playing: d.tune == s) { pick(s) } }
        }
    }
    private func pick(_ s: Song) {
        Haptics.select()
        d.listen(s)
        d.chosen = Plan(song: s, level: p.save.settings.level, input: p.save.settings.input)
    }
}

struct SongRow: View {
    var song: Song
    var playing: Bool
    var action: () -> Void
    private let p = Profile.shared
    var body: some View {
        let locked = song.origin == .bundled && !song.isFree && !Store.shared.unlimited
        Button(action: action) {
            HStack(spacing: 14) {
                Cover(song: song)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.strong(18)).tracking(-0.2).underline(playing).lineLimit(2).multilineTextAlignment(.leading)
                    Text("\(song.artist), \(Int(song.bpm)) BPM").font(.plain(15)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if locked { Text("Pro").font(.plain(15)) } else if p.stars(song) > 0 { Stars(count: p.stars(song), size: 12) }
            }
            .padding(.vertical, 7)
        }
        .buttonStyle(Press())
    }
}

/// Everything about a song before it starts.
struct SongCard: View {
    @State var plan: Plan
    @State private var d = Director.shared
    private let p = Profile.shared

    var body: some View {
        let song = plan.song, allowed = d.allowed(plan)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                Cover(song: song, size: 92)
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title).title(26).lineLimit(3).minimumScaleFactor(0.7)
                    Text("\(song.artist), \(Int(song.bpm)) BPM, \(song.length)").font(.plain(15))
                    if let s = plan.stage { Text("\(s.world.title), stage \(s.number + 1)").font(.plain(15)) } else if plan.daily { Text("Today’s daily song").font(.plain(15)) }
                }
                Spacer(minLength: 0)
            }
            if let s = plan.stage {
                Text("**\(s.twist == .none ? plan.level.title : "\(plan.level.title), \(s.twist.title.lowercased())").** \(s.twist == .none ? plan.level.text : s.twist.text)")
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    Choice(options: Level.allCases.map { ($0, $0.title) }, picked: plan.level) {
                        plan.level = $0
                        p.save.settings.level = $0
                    }
                    Text(plan.level.text).font(.plain(15))
                }
            }
            Choice(options: [(.feet, "With my feet"), (.fingers, "With my fingers")], picked: plan.input) {
                plan.input = $0
                p.save.settings.input = $0
            }
            if let b = p.best(song, plan.level) {
                HStack(spacing: 10) {
                    Text("Best: **\(b.score.formatted())**, \(Int((b.accuracy * 100).rounded()))%\(b.full ? ", no miss" : "")")
                    Spacer(minLength: 0)
                    Stars(count: b.stars)
                }
            }
            MainButton(allowed ? "Play" : "See Pro") { d.play(plan) }
            if !Store.shared.unlimited { Text("\(max(0, Profile.freeSongs - p.save.playsToday)) of \(Profile.freeSongs) free songs left today").font(.plain(14)).frame(maxWidth: .infinity) }
        }
        .padding(24).padding(.bottom, -6)
        .background(alignment: .bottom) { UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12).fill(song.world.look.sheet).ignoresSafeArea(edges: .bottom) }
        .accessibilityAction(.escape) { d.chosen = nil }
    }
}
extension Level {
    var text: String { ["Few steps, plenty of time.", "A step for most beats.", "Quick feet and closer timing.", "Every sound gets a step."][index] }
}
