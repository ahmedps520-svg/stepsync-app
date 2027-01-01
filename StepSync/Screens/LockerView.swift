import SwiftUI

struct LockerView: View {
    @State private var d = Director.shared
    @State private var at: String?
    private let p = Profile.shared

    var body: some View {
        let now = Skins.named(at ?? p.save.sneaker), owned = p.owns(now, pro: Store.shared.pro)
        VStack(spacing: 0) {
            Header(title: "Shoes") {
                Text("\(Skins.all.filter { p.owns($0, pro: Store.shared.pro) }.count)/\(Skins.all.count)").font(.wide(14)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 42).panel(21)
            }
            Spacer()
            VStack(spacing: 14) {
                Text(now.title).font(.wide(28)).foregroundStyle(.white).glow(.leftFoot, 10).contentTransition(.opacity)
                Text(hint(now, owned)).font(.subheadline.weight(.semibold)).foregroundStyle(owned ? Color.mint : .white.opacity(0.8))
                ScrollView(.horizontal) {
                    HStack(spacing: 11) {
                        ForEach(Skins.all) { s in
                            let mine = p.owns(s, pro: Store.shared.pro)
                            Button {
                                Haptics.select()
                                Player.shared.effect(.tap, volume: 0.5)
                                withAnimation(.snappy) { at = s.id }
                                d.show.skin = s.skin
                                if mine {
                                    p.save.sneaker = s.id
                                    p.store()
                                }
                            } label: {
                                ZStack {
                                    Circle().fill(LinearGradient(colors: [swatch(s.skin.upper), swatch(s.skin.cap)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    Circle().trim(from: 0.08, to: 0.42).stroke(swatch(s.skin.stripes), lineWidth: 7).padding(13)
                                    Circle().strokeBorder(.white.opacity(now.id == s.id ? 1 : 0.25), lineWidth: now.id == s.id ? 3.5 : 1.5)
                                    if !mine { Image(systemName: s.key == .pro ? "crown.fill" : "lock.fill").font(.system(size: 17, weight: .black)).foregroundStyle(s.key == .pro ? Color.gold : .white).shadow(color: .black, radius: 4) }
                                }
                                .frame(width: 64, height: 64)
                            }
                            .buttonStyle(Press(depth: 0.88)).accessibilityLabel("\(s.title)\(mine ? "" : ", locked")").accessibilityAddTraits(now.id == s.id ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                if now.key == .pro, !owned { BigButton(title: "GET PRO", symbol: "crown.fill") { d.sheet = .pro }.padding(.horizontal, 20) }
            }
            .padding(.vertical, 20).panel(34).padding(.horizontal, 10).padding(.bottom, 6)
        }
        .onDisappear { d.show.skin = p.sneaker.skin }
    }
    private func swatch(_ c: SIMD4<Float>) -> Color { Color(Color3(c.x, c.y, c.z)) }
    private func hint(_ s: Sneaker, _ owned: Bool) -> String {
        if owned { return p.save.sneaker == s.id ? "On your feet" : "Yours" }
        switch s.key {
        case .free: return ""
        case .level(let n): return "Reach level \(n)"
        case .stars(let n): return "Collect \(n) stars, you have \(p.stars)"
        case .streak(let n): return "Play \(n) days in a row"
        case .pro: return "Comes with Pro"
        }
    }
}
