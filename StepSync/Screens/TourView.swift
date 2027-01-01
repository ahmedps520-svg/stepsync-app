import SwiftUI

/// Eight sheets of paper below each other. The stages of each are footprints:
/// those already walked are printed in color.
struct TourView: View {
    @State private var d = Director.shared
    private let p = Profile.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Word("Back") { d.back() }
                Spacer()
                Text("\(p.save.tour.values.reduce(0, +)) of \(Tour.worlds.reduce(0) { $0 + Tour.stages($1).count * 3 }) stars")
                Spacer()
                Text("Tour").font(.strong(21)).tracking(-0.4).accessibilityAddTraits(.isHeader)
            }
            .frame(height: 48).padding(.horizontal, 24).padding(.top, 8)
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 0) { ForEach(Tour.worlds) { world($0).id($0) } }
                }
                .scrollIndicators(.hidden).ignoresSafeArea(edges: .bottom)
                .onAppear { if let s = Tour.next(p.save), s.world != Tour.worlds[0] { scroll.scrollTo(s.world, anchor: .top) } }
            }
        }
    }

    private func world(_ w: World) -> some View {
        let open = Tour.isOpen(w, p.save), stages = Tour.stages(w), place = Tour.worlds.firstIndex(of: w)!
        let pro = place >= Tour.free && !Store.shared.unlimited
        let next = Tour.next(p.save)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(w.title).title(32)
                Spacer(minLength: 12)
                Text(pro ? "Pro" : "\(Tour.stars(w, p.save)) of \(stages.count * 3) stars")
            }
            Text(open ? "Floor \(place + 1)" : "Opens with \(Tour.needed(w)) stars on \(Tour.worlds[place - 1].title)").padding(.top, 2)
            HStack(alignment: .top, spacing: 0) {
                ForEach(stages) { s in stop(s, open: open && Tour.isOpen(s, p.save), next: s == next, sole: Shoes.all[(place * 5 + 1) % Shoes.all.count].id) }
            }
            .padding(.top, 20).padding(.horizontal, -6)
        }
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 30).background(w.look.sheet)
    }

    private func stop(_ s: Stage, open: Bool, next: Bool, sole: String) -> some View {
        let stars = p.save.tour[s.id] ?? 0, foot: Foot = s.number % 2 == 0 ? .left : .right
        return Button {
            guard open, let song = Library.shared.song(s.song) else {
                Haptics.failure()
                return
            }
            d.chosen = Plan(song: song, level: s.level, input: p.save.settings.input, stage: s, first: !p.save.learned)
            d.listen(song)
        } label: {
            VStack(spacing: 7) {
                Sole(id: sole, width: 38, foot: foot).foregroundStyle(stars > 0 ? Color(s.world.look.color(foot)) : Color.ink.opacity(open ? 1 : 0.2)).rotationEffect(.degrees(foot == .left ? -5 : 5)).padding(.top, foot == .left ? 0 : 24)
                Text(s.twist == .none ? "\(s.number + 1)" : s.twist.title).font(.strong(15)).lineLimit(1).minimumScaleFactor(0.7)
                if open, stars > 0 { Stars(count: stars, size: 9) } else if next { Text("Next").font(.plain(14)) }
            }
            .opacity(open ? 1 : 0.75).frame(maxWidth: .infinity)
        }
        .buttonStyle(Press())
        .accessibilityLabel("Stage \(s.number + 1), \(Library.shared.song(s.song)?.title ?? ""), \(open ? "\(stars) stars" : "locked")")
    }
}
