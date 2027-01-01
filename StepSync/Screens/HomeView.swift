import SwiftUI

struct HomeView: View {
    @State private var d = Director.shared
    @State private var profile = Profile.shared
    @State private var store = Store.shared
    private let small = UIScreen.main.bounds.height < 700

    /// The stage that is next, or the song the player went to with the arrows.
    private var plan: Plan? {
        guard let song = d.front else { return nil }
        let s = profile.save, stage = d.turned == nil ? Tour.next(s) : nil
        return Plan(song: song, level: stage?.level ?? s.settings.level, input: s.settings.input, stage: stage, first: !s.learned)
    }

    var body: some View {
        ZStack {
            GeometryReader { g in
                // Swiping does the same as the arrows.
                Color.clear.contentShape(.rect).gesture(DragGesture(minimumDistance: 24).onEnded { if abs($0.translation.width) > 40 { d.turn($0.translation.width < 0 ? 1 : -1) } })
                HStack {
                    Tool(.prev, "Previous song") { d.turn(-1) }
                    Spacer()
                    Tool(.next, "Next song") { d.turn(1) }
                }
                .padding(.horizontal, 18).offset(y: g.size.height * (small ? 0.2 : 0.37))
            }
            VStack(spacing: 0) {
                top
                Spacer(minLength: 0)
                if let plan { base(plan) }
            }
        }
    }

    private var top: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                Logo(size: small ? 27 : 33)
                if !store.unlimited {
                    Button { d.sheet = .pro } label: { Text("Pro").font(.text(20)).foregroundStyle(Color(hex: 0x2b0f2e)).padding(.horizontal, 12).frame(height: 30).plate(.gold, top: Color(hex: 0xfff3b0), bottom: Color(hex: 0xe8901c), lift: 3).frame(minWidth: 52, minHeight: 44, alignment: .topLeading) }.buttonStyle(Press())
                }
            }
            Spacer(minLength: 0)
            let tools = small ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(spacing: 20))
            tools {
                Tool(.gear, "Settings") { d.sheet = .settings }
                Tool(.cup, "Level \(profile.level) and missions", badge: "\(profile.level)") { d.sheet = .missions }
                Tool(.day, "Daily song, \(profile.save.daily.map { $0.formatted() } ?? "new")", badge: profile.save.daily == nil ? "New" : nil) { if let p = Daily.plan() { d.chosen = p } }
            }
        }
        .padding(.horizontal, 24).padding(.top, 10)
    }

    private func base(_ plan: Plan) -> some View {
        let song = plan.song, s = profile.save.settings, open = d.allowed(plan)
        return VStack(spacing: 0) {
            Button { d.go(.songs) } label: {
                HStack(spacing: 14) {
                    Cover(song: song, size: small ? 52 : 64)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(song.title).font(.text(song.title.count > 24 ? 25 : 30)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                        Text("\(song.artist), \(Int(song.bpm)) BPM").font(.text(20)).foregroundStyle(Color.soft).lineLimit(1).padding(.top, 1).padding(.bottom, 5)
                        HStack(spacing: 12) {
                            if let n = song.rating { Flames(count: n) }
                            if !open, !store.unlimited { Text("Pro").font(.text(18)).foregroundStyle(Color.gold) } else if let stage = plan.stage { Text("\(stage.world.title) \(stage.number + 1)").font(.text(18)).foregroundStyle(Color.gold).lineLimit(1) }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10).frame(minHeight: small ? 76 : 92).plate()
            }
            .buttonStyle(Press()).id(song.id).transition(.opacity)
            HStack(spacing: 16) {
                if let stage = plan.stage { Chip(stage.level.title, tone: stage.level.color) { d.go(.tour) } } else {
                    Chip(s.level.title, tone: s.level.color) { profile.save.settings.level = Level.allCases[(s.level.index + 1) % 4] }
                }
                Chip(s.input == .feet ? "Feet" : "Fingers", icon: s.input.icon) { profile.save.settings.input = s.input == .feet ? .fingers : .feet }
            }
            .padding(.top, 16)
            MainButton(open ? "Play" : "See Pro", size: small ? 22 : 26, height: small ? 56 : 72) { d.play(plan) }.padding(.top, 18)
            HStack(spacing: 0) {
                link("Tour", .tour) { d.go(.tour) }
                link("Songs", .songs) { d.go(.songs) }
                link("My music", .plus) { d.go(.mine) }
                link("Shoes", .shoes) { d.go(.locker) }
            }
            .padding(.top, small ? 10 : 18).padding(.horizontal, -8)
        }
        .padding(.horizontal, 24).padding(.top, small ? 20 : 40).padding(.bottom, 2).based().begins(.home)
    }
    private func link(_ title: String, _ icon: Icon.Name, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            VStack(spacing: 4) {
                Icon(icon).frame(width: 27, height: 27)
                Text(title).font(.text(20)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 56).shadow(color: .edge, radius: 0, y: 2)
        }
        .buttonStyle(Press()).accessibilityLabel(title)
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

/// The top of a page that slides up.
struct Title: View {
    var title: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.big(22)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Tool(.cross, "Done") { dismiss() }
        }
        .padding(.top, 26).padding(.bottom, 20)
    }
}
struct Head: View {
    var title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title).font(.big(14)).foregroundStyle(Color.gold).padding(.top, 32).padding(.bottom, 12).accessibilityAddTraits(.isHeader) }
}

struct MissionsView: View {
    private let p = Profile.shared
    var body: some View {
        let from = Profile.needed(for: p.level), to = Profile.needed(for: p.level + 1)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Title(title: "Level \(p.level)")
                Meter(value: p.progress, height: 22).padding(3)
                Text("\((p.save.xp - from).formatted()) of \((to - from).formatted()) XP to level \(p.level + 1)").foregroundStyle(Color.soft).padding(.top, 10)
                Head("Today")
                VStack(spacing: 14) { ForEach(p.missions) { mission($0) } }
                if p.streak > 0 {
                    HStack(spacing: 10) {
                        Icon(.flame).fill(Color(hex: 0xff9430)).frame(width: 26, height: 26)
                        Text(p.streak == 1 ? "You played today. Come back tomorrow." : "\(p.streak) days in a row")
                    }
                    .padding(.top, 18)
                }
                Head("All time")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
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
        .scrollIndicators(.hidden)
    }
    private func mission(_ m: Mission) -> some View {
        let done = p.done(m), ready = p.save.claimed.contains(m.id)
        return HStack(spacing: 14) {
            Icon(ready ? .check : .star).fill(ready ? Color(hex: 0x54d97a) : .gold).frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 8) {
                Text(m.title).font(.text(22)).foregroundStyle(ready ? Color.soft : .white)
                if !ready, m.amount > 1 { Meter(value: Double(done) / Double(m.amount), height: 10).padding(.horizontal, 3) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(ready ? "Done" : "+\(m.xp) XP").foregroundStyle(ready ? Color(hex: 0x54d97a) : .gold)
        }
        .padding(.horizontal, 14).padding(.vertical, 14).plate().accessibilityElement(children: .combine)
    }
    private func number(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.big(17)).lineLimit(1).minimumScaleFactor(0.5)
            Text(title).foregroundStyle(Color.soft)
        }
        .padding(.vertical, 14).padding(.horizontal, 6).frame(maxWidth: .infinity).plate(.low, top: .panel).accessibilityElement(children: .combine)
    }
}
