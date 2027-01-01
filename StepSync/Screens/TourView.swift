import SwiftUI

/// Eight streets below each other. The stages of each are tiles, red for the
/// left foot and cyan for the right, like in the game.
struct TourView: View {
    @State private var d = Director.shared
    private let p = Profile.shared

    var body: some View {
        VStack(spacing: 0) {
            Header(title: "Tour") {
                HStack(spacing: 7) {
                    Icon(.star).fill(Color.gold).frame(width: 20, height: 20)
                    Text("\(p.save.tour.values.reduce(0, +)) of \(Tour.worlds.reduce(0) { $0 + Tour.stages($1).count * 3 })")
                }
                .accessibilityElement().accessibilityLabel("\(p.save.tour.values.reduce(0, +)) stars")
            }
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 24) { ForEach(Tour.worlds) { world($0).id($0) } }.padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 50)
                }
                .scrollIndicators(.hidden).ignoresSafeArea(edges: .bottom)
                .onAppear { if let s = Tour.next(p.save), s.world != Tour.worlds[0] { scroll.scrollTo(s.world, anchor: .top) } }
            }
        }
        .sheeted(0.72)
    }

    private func world(_ w: World) -> some View {
        let open = Tour.isOpen(w, p.save), stages = Tour.stages(w), place = Tour.worlds.firstIndex(of: w)!
        let pro = place >= Tour.free && !Store.shared.unlimited, next = Tour.next(p.save)
        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Pictures.giant(w).frame(width: 64, height: 64).framed(.edge, 3).saturation(open ? 1 : 0).brightness(open ? 0 : -0.25).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 7) {
                    Text(w.title).font(.big(15)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                    Text(open ? "With \(w.place.giant)" : "Opens with \(Tour.needed(w)) stars from \(Tour.worlds[place - 1].title)").font(.text(19)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if pro { Text("Pro").foregroundStyle(Color.gold) } else if open { Text("\(Tour.stars(w, p.save)) of \(stages.count * 3)").foregroundStyle(Color.gold) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 16) {
                ForEach(stages) { s in stop(s, open: open && Tour.isOpen(s, p.save), next: s == next) }
            }
        }
        .padding(16).padding(.top, 2).plate()
    }

    private func stop(_ s: Stage, open: Bool, next: Bool) -> some View {
        let stars = p.save.tour[s.id] ?? 0, foot: Foot = s.number % 2 == 0 ? .left : .right, red = foot == .left
        let face = !open ? Color(hex: 0x3a2a63) : next ? .gold : Color(hex: red ? 0xf0243f : 0x1fb6d0), light = !open ? Color(hex: 0x4d3b7c) : Color(hex: next ? 0xfff3b0 : red ? 0xff8a98 : 0x9ff2ff), deep = Color(hex: !open ? 0x1e1338 : next ? 0xe8901c : red ? 0x8c1029 : 0x0c6478)
        return Button {
            guard open, let song = Library.shared.song(s.song) else {
                Haptics.failure()
                return
            }
            d.chosen = Plan(song: song, level: s.level, input: p.save.settings.input, stage: s, first: !p.save.learned)
            d.listen(song)
        } label: {
            VStack(spacing: 6) {
                if open { Text("\(s.number + 1)").font(.big(20)).foregroundStyle(next ? Color(hex: 0x2b0f2e) : .white) } else { Icon(.lock).fill(Color(hex: 0x8a7ab8)).frame(width: 22, height: 22) }
                Text(s.twist == .none ? s.level.title : s.twist.title).font(.text(17)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(next ? Color(hex: 0x2b0f2e) : .white.opacity(open ? 1 : 0.6))
                if open, !next || stars > 0 { Stars(count: stars, size: 13).padding(.horizontal, 5).padding(.vertical, 3).background(Color.edge.opacity(0.55)) }
            }
            .padding(.top, 10).padding(.bottom, 14).frame(maxWidth: .infinity, minHeight: 88).plate(face, top: light, bottom: deep, lift: 5, foot: 9)
        }
        .buttonStyle(Press())
        .accessibilityLabel("Stage \(s.number + 1), \(Library.shared.song(s.song)?.title ?? ""), \(open ? "\(stars) stars" : "locked")")
    }
}
