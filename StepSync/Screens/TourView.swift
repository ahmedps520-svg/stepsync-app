import SwiftUI

struct TourView: View {
    @State private var d = Director.shared
    private let p = Profile.shared

    var body: some View {
        VStack(spacing: 0) {
            Header(title: "World Tour") {
                HStack(spacing: 6) {
                    Image(systemName: "star.fill").foregroundStyle(Color.gold)
                    Text("\(p.save.tour.values.reduce(0, +))").font(.wide(15)).foregroundStyle(.white)
                }
                .padding(.horizontal, 14).frame(height: 42).panel(21)
            }
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 26) { ForEach(Tour.worlds) { world($0).id($0) } }.padding(.horizontal, 16).padding(.vertical, 8).padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .onAppear { if let s = Tour.next(p.save) { scroll.scrollTo(s.world, anchor: .top) } }
            }
        }
    }

    private func world(_ w: World) -> some View {
        let open = Tour.isOpen(w, p.save), stages = Tour.stages(w), look = w.look, place = Tour.worlds.firstIndex(of: w)!
        let pro = place >= Tour.free && !Store.shared.unlimited
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("WORLD \(place + 1)").font(.wide(11, .heavy)).foregroundStyle(Color(look.accent))
                    Text(w.title).font(.wide(23)).foregroundStyle(.white)
                }
                Spacer()
                if pro { Label("Pro", systemImage: "crown.fill").font(.caption.weight(.heavy)).foregroundStyle(Color.gold) }
                else if !open { Label("\(Tour.stars(Tour.worlds[place - 1], p.save))/\(Tour.needed(w))", systemImage: "lock.fill").font(.caption.weight(.heavy)).foregroundStyle(.white.opacity(0.7)) }
                else { Label("\(Tour.stars(w, p.save))/\(stages.count * 3)", systemImage: "star.fill").font(.caption.weight(.heavy)).foregroundStyle(Color.gold) }
            }
            ZStack {
                Trail(count: stages.count).stroke(.white.opacity(0.16), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                Trail(count: stages.count).trim(from: 0, to: stages.count > 1 ? CGFloat(stages.filter { p.save.tour[$0.id] ?? 0 > 0 }.count) / CGFloat(stages.count - 1) : 0)
                    .stroke(LinearGradient(colors: [Color(look.left), Color(look.right)], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                GeometryReader { g in
                    ForEach(stages) { s in stop(s, open: open && Tour.isOpen(s, p.save), look: look).position(Trail.place(s.number, of: stages.count, in: g.size)) }
                }
            }
            .frame(height: CGFloat((stages.count + 2) / 3) * 104)
        }
        .padding(18)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous).fill(LinearGradient(colors: [Color(look.middle * 1.5).opacity(0.94), Color(look.low * 0.8).opacity(0.9)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.2)))
        }
        .saturation(open ? 1 : 0.25).opacity(open ? 1 : 0.75)
    }

    private func stop(_ s: Stage, open: Bool, look: World.Look) -> some View {
        let stars = p.save.tour[s.id] ?? 0, boss = s.twist == .boss, size: CGFloat = boss ? 66 : 56
        return Button {
            guard open, let song = Library.shared.song(s.song) else {
                Haptics.failure()
                return
            }
            d.chosen = Plan(song: song, level: s.level, input: p.save.settings.input, stage: s, first: !p.save.learned)
            d.listen(song)
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(open ? AnyShapeStyle(LinearGradient(colors: boss ? [.gold, .orange] : [Color(look.left), Color(look.right)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color(white: 0.22)))
                    Circle().strokeBorder(.white.opacity(open ? 0.85 : 0.2), lineWidth: 3)
                    if !open { Image(systemName: "lock.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(.white.opacity(0.5)) }
                    else if s.twist != .none { Image(systemName: s.twist.symbol).font(.system(size: 22, weight: .black)).foregroundStyle(.white) }
                    else { Text("\(s.number + 1)").font(.wide(21)).foregroundStyle(.white) }
                }
                .frame(width: size, height: size).shadow(color: open && stars == 0 ? .white.opacity(0.7) : .black.opacity(0.35), radius: open && stars == 0 ? 12 : 5)
                Stars(count: stars, size: 11)
            }
        }
        .buttonStyle(Press(depth: 0.88))
        .accessibilityLabel("Stage \(s.number + 1), \(Library.shared.song(s.song)?.title ?? ""), \(open ? "\(stars) stars" : "locked")")
    }

    /// A winding path, three stops in a row.
    struct Trail: Shape {
        var count: Int
        static func place(_ i: Int, of count: Int, in size: CGSize) -> CGPoint {
            let rows = (count + 2) / 3, row = i / 3, col = row % 2 == 0 ? i % 3 : 2 - i % 3
            return CGPoint(x: size.width * (0.15 + 0.35 * CGFloat(col)), y: size.height * (CGFloat(row) + 0.5) / CGFloat(rows) + (col == 1 ? 10 : -4))
        }
        func path(in r: CGRect) -> Path {
            Path { p in
                guard count > 0 else { return }
                p.move(to: Self.place(0, of: count, in: r.size))
                for i in 1..<max(1, count) {
                    let a = Self.place(i - 1, of: count, in: r.size), b = Self.place(i, of: count, in: r.size)
                    if i % 3 == 0 {  // around the corner
                        let out: CGFloat = (i / 3) % 2 == 1 ? 46 : -46
                        p.addCurve(to: b, control1: CGPoint(x: a.x + out, y: a.y + 12), control2: CGPoint(x: b.x + out, y: b.y - 12))
                    } else {
                        let m = (a.x + b.x) / 2
                        p.addCurve(to: b, control1: CGPoint(x: m, y: a.y), control2: CGPoint(x: m, y: b.y))
                    }
                }
            }
        }
    }
}
