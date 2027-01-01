import SwiftUI

struct SongsView: View {
    @State private var d = Director.shared
    @State private var world: World?
    @State private var search = ""
    private let p = Profile.shared

    private var songs: [Song] {
        Library.shared.all.filter { s in
            (world == nil || s.world == world) && (search.isEmpty || s.title.localizedCaseInsensitiveContains(search) || s.artist.localizedCaseInsensitiveContains(search) || s.genre.localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        VStack(spacing: 10) {
            Header(title: "Songs") { RoundButton(symbol: "shuffle", label: "Random song") { if let s = songs.randomElement() { pick(s) } } }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6))
                TextField("Title, artist or style", text: $search).foregroundStyle(.white).submitLabel(.done).autocorrectionDisabled()
                if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.6)) }.accessibilityLabel("Clear") }
            }
            .padding(.horizontal, 14).frame(height: 44).panel(22).padding(.horizontal, 16)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip("All", world == nil) { world = nil }
                    ForEach(Tour.worlds) { w in chip(w.title, world == w) { world = w } }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            ScrollView {
                LazyVStack(spacing: 9) { ForEach(songs) { s in SongRow(song: s, playing: d.tune == s) { pick(s) } } }.padding(.horizontal, 16).padding(.bottom, 40)
                if songs.isEmpty { Text("Nothing found").font(.headline).foregroundStyle(.white.opacity(0.7)).padding(.top, 60) }
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
        }
    }
    private func pick(_ s: Song) {
        Haptics.select()
        d.listen(s)
        d.chosen = Plan(song: s, level: p.save.settings.level, input: p.save.settings.input)
    }
    private func chip(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            withAnimation(.snappy) { action() }
        } label: {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(on ? Color.ink : .white).padding(.horizontal, 14).frame(height: 36).background { if on { Capsule().fill(.white) } else { Capsule().fill(.white.opacity(0.13)) } }
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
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
            HStack(spacing: 13) {
                Cover(song: song).overlay { if playing { RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.45)).overlay(Image(systemName: "waveform").font(.title3.weight(.black)).foregroundStyle(.white).symbolEffect(.variableColor.iterative)) } }
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title).font(.headline.weight(.heavy)).foregroundStyle(.white).lineLimit(1)
                    Text(song.artist).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                    Text("\(song.genre.isEmpty ? "" : song.genre + " · ")\(Int(song.bpm)) BPM · \(song.length)").font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if locked { Image(systemName: "crown.fill").foregroundStyle(Color.gold).accessibilityLabel("Pro") } else if p.stars(song) > 0 { Stars(count: p.stars(song), size: 12) } else { Image(systemName: "play.fill").foregroundStyle(.white.opacity(0.75)) }
            }
            .padding(10).panel(22, strength: 0.45)
        }
        .buttonStyle(Press(depth: 0.97))
    }
}

/// Everything about a song before it starts.
struct SongCard: View {
    @State var plan: Plan
    @State private var d = Director.shared
    private let p = Profile.shared

    var body: some View {
        let song = plan.song, allowed = d.allowed(plan)
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture { close() }.accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            VStack(spacing: 15) {
                HStack(spacing: 15) {
                    Cover(song: song, size: 86)
                    VStack(alignment: .leading, spacing: 4) {
                        if let s = plan.stage { Text("\(s.world.title.uppercased()) · STAGE \(s.number + 1)").font(.wide(10, .heavy)).foregroundStyle(Color(song.world.look.accent)) } else if plan.daily { Text("DAILY CHALLENGE").font(.wide(10, .heavy)).foregroundStyle(Color.gold) }
                        Text(song.title).font(.wide(20)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.7)
                        Text(song.artist).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                        Text("\(Int(song.bpm)) BPM · \(song.length)").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer(minLength: 0)
                }
                if let s = plan.stage, s.twist != .none {
                    Label { Text("**\(s.twist.title).** \(s.twist.text)").font(.footnote) } icon: { Image(systemName: s.twist.symbol).foregroundStyle(Color.gold) }
                        .foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading).padding(12).background(.white.opacity(0.08), in: .rect(cornerRadius: 16))
                }
                if plan.stage == nil {
                    HStack(spacing: 7) {
                        ForEach(Level.allCases) { l in
                            Button {
                                Haptics.select()
                                plan.level = l
                                p.save.settings.level = l
                            } label: {
                                VStack(spacing: 5) {
                                    Text(l.title).font(.wide(12, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                                    Stars(count: p.best(song, l)?.stars ?? 0, size: 8)
                                }
                                .foregroundStyle(plan.level == l ? Color.ink : .white).frame(maxWidth: .infinity, minHeight: 50).background(plan.level == l ? AnyShapeStyle(l.color) : AnyShapeStyle(.white.opacity(0.1)), in: .rect(cornerRadius: 15))
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(plan.level == l ? .isSelected : [])
                        }
                    }
                } else {
                    HStack {
                        Text(plan.level.title).font(.wide(13, .heavy)).foregroundStyle(Color.ink).padding(.horizontal, 12).padding(.vertical, 6).background(plan.level.color, in: .capsule)
                        Text(plan.level.text).font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.75))
                        Spacer(minLength: 0)
                    }
                }
                HStack(spacing: 7) {
                    way(.feet, "With my feet", "shoe.2.fill")
                    way(.fingers, "With my fingers", "hand.tap.fill")
                }
                if let b = p.best(song, plan.level) {
                    HStack {
                        Text("Best").foregroundStyle(.white.opacity(0.65))
                        Text(b.score.formatted()).font(.wide(15))
                        Spacer()
                        Text("\(Int((b.accuracy * 100).rounded()))%")
                        if b.full { Label("Full combo", systemImage: "flame.fill").foregroundStyle(.orange) }
                    }
                    .font(.footnote.weight(.bold)).foregroundStyle(.white)
                }
                BigButton(title: allowed ? "START" : "UNLOCK WITH PRO", symbol: allowed ? "play.fill" : "crown.fill") { d.play(plan) }
                if !Store.shared.unlimited {
                    Text("\(max(0, Profile.freeSongs - p.save.playsToday)) of \(Profile.freeSongs) free songs left today").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
                }
                if let c = song.credit { Text(c).font(.caption2).foregroundStyle(.white.opacity(0.5)).lineLimit(2).multilineTextAlignment(.center) }
            }
            .padding(20).panel(34, strength: 0.72).padding(.horizontal, 10).padding(.bottom, 6)
        }
    }
    private func close() {
        Player.shared.effect(.back, volume: 0.5)
        d.chosen = nil
    }
    private func way(_ i: Save.Settings.Input, _ title: String, _ symbol: String) -> some View {
        Button {
            Haptics.select()
            plan.input = i
            p.save.settings.input = i
        } label: {
            Label(title, systemImage: symbol).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 46)
                .background(.white.opacity(plan.input == i ? 0.2 : 0.06), in: .rect(cornerRadius: 15)).overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(plan.input == i ? 0.9 : 0.1), lineWidth: 1.5))
        }
        .buttonStyle(Press()).accessibilityAddTraits(plan.input == i ? .isSelected : [])
    }
}
