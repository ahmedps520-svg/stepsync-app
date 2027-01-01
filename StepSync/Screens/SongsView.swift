import SwiftUI

struct SongsView: View {
    @State private var d = Director.shared
    @State private var search = ""
    @State private var heat = 0  // flames to show, 0 for all
    private let p = Profile.shared

    private func fits(_ s: Song) -> Bool { (heat == 0 || s.rating == heat) && (search.isEmpty || [s.title, s.artist, s.genre, s.world.title].contains { $0.localizedCaseInsensitiveContains(search) }) }
    var body: some View {
        let songs = Library.shared.all.filter(fits), own = songs.filter { $0.origin == .own }
        VStack(spacing: 0) {
            Header(title: "Songs") { Tool(.flip, "Surprise me") { if let s = songs.randomElement() { pick(s) } } }
            HStack(spacing: 12) {
                TextField("", text: $search, prompt: Text("Title, artist or style").foregroundStyle(Color.soft)).font(.text(20)).submitLabel(.done).autocorrectionDisabled()
                if !search.isEmpty { Button { search = "" } label: { Icon(.cross).fill(Color.soft).frame(width: 18, height: 18).frame(width: 40, height: 44) }.accessibilityLabel("Clear") }
            }
            .padding(.leading, 14).frame(height: 46).plate(.low, top: .black).padding(.horizontal, 24)
            filter.padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 10)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !own.isEmpty { group("My music", nil, own) }
                    ForEach(Tour.worlds) { w in
                        let here = songs.filter { $0.origin == .bundled && $0.world == w }
                        if !here.isEmpty { group(w.title, w, here) }
                    }
                    if songs.isEmpty { Text(search.isEmpty ? "No song with that difficulty." : "No song with “\(search)”.").padding(.top, 30) }
                }
                .padding(.horizontal, 24).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately).ignoresSafeArea(edges: .bottom)
        }
        .sheeted()
    }
    private var filter: some View {
        HStack(spacing: 12) {
            ForEach(0..<5) { n in
                Button {
                    Haptics.select()
                    heat = n
                } label: {
                    Group { if n == 0 { Text("All").font(.text(20)).foregroundStyle(heat == 0 ? Color(hex: 0x2b0f2e) : .white) } else { Flames(count: n, size: 14, rest: false) } }
                        .padding(.bottom, 2).frame(maxWidth: .infinity, minHeight: 42).plate(heat == n ? .white : .panel, top: heat == n ? .white : .raised, bottom: heat == n ? .soft : .low, lift: 3)
                }
                .buttonStyle(Press()).accessibilityLabel(n == 0 ? "All difficulties" : "Difficulty \(n) of 4").accessibilityAddTraits(heat == n ? .isSelected : [])
            }
        }
    }
    private func group(_ title: String, _ w: World?, _ songs: [Song]) -> some View {
        Group {
            HStack(spacing: 14) {
                if let w { Pictures.giant(w).frame(width: 40, height: 40).framed(.edge, 3).accessibilityHidden(true) }
                Text(title).font(.big(13)).lineLimit(1).accessibilityAddTraits(.isHeader)
            }
            .padding(.top, 20).padding(.bottom, 8).padding(.leading, 3)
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
        let locked = song.origin == .bundled && !song.isFree && !Store.shared.unlimited, best = Level.allCases.compactMap { p.best(song, $0)?.score }.max()
        Button(action: action) {
            HStack(spacing: 14) {
                Cover(song: song)
                VStack(alignment: .leading, spacing: 0) {
                    Text(song.title).font(.text(24)).lineLimit(2).multilineTextAlignment(.leading)
                    Text("\(song.artist), \(Int(song.bpm)) BPM").font(.text(18)).foregroundStyle(Color.soft).lineLimit(1).padding(.bottom, 4)
                    if let n = song.rating { Flames(count: n) }
                }
                Spacer(minLength: 0)
                if locked { Icon(.lock).fill(Color.soft).frame(width: 20, height: 20).accessibilityLabel("Pro") } else if let best {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(best.formatted()).font(.text(20)).foregroundStyle(Color.gold)
                        Stars(count: p.stars(song), size: 13)
                    }
                }
            }
            .padding(10).background { if playing { Color.panel.overlay { Rectangle().strokeBorder(Color.gold, lineWidth: 3) } } }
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
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Cover(song: song, size: 92).framed(.edge, 3)
                VStack(alignment: .leading, spacing: 2) {
                    if let s = plan.stage { Text("\(s.world.title), stage \(s.number + 1)").foregroundStyle(Color.gold) } else if plan.daily { Text("Today’s daily song").foregroundStyle(Color.gold) }
                    Text(song.title).font(.text(30)).lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    Text("\(song.artist), \(Int(song.bpm)) BPM, \(song.length)").font(.text(18)).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.8)
                    if let n = song.rating { Flames(count: n, size: 20).padding(.top, 2) }
                }
                Spacer(minLength: 0)
            }
            if let s = plan.stage {
                HStack(alignment: .top, spacing: 10) {
                    plan.level.color.frame(width: 14, height: 14).padding(.top, 5)
                    Text("\(s.twist == .none ? plan.level.title : "\(plan.level.title), \(s.twist.title.lowercased())"). \(s.twist == .none ? plan.level.text : s.twist.text)").fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Choice(options: Level.allCases.map { ($0, $0.title) }, picked: plan.level) {
                        plan.level = $0
                        p.save.settings.level = $0
                    }
                    Text(plan.level.text).foregroundStyle(Color.soft)
                }
            }
            HStack(spacing: 14) {
                ForEach([Save.Settings.Input.feet, .fingers], id: \.self) { way in
                    Chip(way == .feet ? "With my feet" : "With my fingers", icon: way.icon, on: plan.input == way) {
                        plan.input = way
                        p.save.settings.input = way
                    }
                }
            }
            if let b = p.best(song, plan.level) {
                HStack(spacing: 10) {
                    Text("Best \(b.score.formatted()), \(Int((b.accuracy * 100).rounded()))%\(b.full ? ", no miss" : "")").foregroundStyle(Color.gold)
                    Spacer(minLength: 0)
                    Stars(count: b.stars, size: 18)
                }
            }
            MainButton(allowed ? "Play" : "See Pro", size: 24, height: 68) { d.play(plan) }
            if !Store.shared.unlimited { Text("\(max(0, Profile.freeSongs - p.save.playsToday)) of \(Profile.freeSongs) free songs left today").font(.text(18)).foregroundStyle(Color.soft).frame(maxWidth: .infinity) }
        }
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 10)
        .background(alignment: .bottom) { Color.panel.overlay(alignment: .top) { Color.raised.frame(height: 5) }.background { Color.edge.padding(.top, -5) }.ignoresSafeArea(edges: .bottom) }
        .accessibilityAction(.escape) { d.chosen = nil }
    }
}
extension Level {
    var text: String { ["Few steps, plenty of time.", "A step for most beats.", "Quick feet and closer timing.", "Every sound gets a step."][index] }
}
