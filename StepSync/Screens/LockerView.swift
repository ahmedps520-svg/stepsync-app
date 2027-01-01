import SwiftUI

struct LockerView: View {
    @State private var d = Director.shared
    @State private var at: String?
    private let p = Profile.shared

    var body: some View {
        let now = Shoes.named(at ?? p.save.sneaker), owned = owns(now)
        VStack(spacing: 0) {
            Header(title: "Shoes")
            Spacer(minLength: 120)
            VStack(alignment: .leading, spacing: 0) {
                Text(now.title).font(.big(22)).lineLimit(1).minimumScaleFactor(0.6).outlined()
                Text(hint(now, owned)).foregroundStyle(owned ? Color.soft : .gold).padding(.top, 10)
                row(now).padding(.horizontal, -24).padding(.vertical, 20)
                if now.key == .pro, !owned { MainButton("See Pro") { d.sheet = .pro } } else { MainButton("Done") { d.back() } }
            }
            .padding(.horizontal, 24).padding(.top, 50).padding(.bottom, 12).based()
        }
        .onDisappear {
            d.show.sneaker = p.sneaker.id
            d.show.locked = false
        }
    }
    private func row(_ now: Sneaker) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(Shoes.all) { s in
                    let mine = owns(s), on = now.id == s.id
                    Button {
                        Haptics.select()
                        Player.shared.effect(.tap, volume: 0.5)
                        at = s.id
                        d.show.sneaker = s.id
                        d.show.locked = !mine
                        if mine {
                            p.save.sneaker = s.id
                            p.store()
                        }
                    } label: {
                        ShoePicture(id: s.id, width: 46).brightness(mine ? 0 : -0.45).saturation(mine ? 1 : 0.3)
                            .overlay { if !mine { Icon(.lock).fill(.white).frame(width: 20, height: 20) } }
                            .frame(width: 64, height: 88).plate(on ? .raised : .panel, top: on ? Color(hex: 0x7a5be0) : .raised).overlay { if on { Rectangle().strokeBorder(Color.gold, lineWidth: 3) } }
                    }
                    .buttonStyle(Press()).accessibilityLabel("\(s.title)\(mine ? "" : ", locked")").accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 28).padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
    }
    private func owns(_ s: Sneaker) -> Bool { p.owns(s, pro: Store.shared.pro) }
    private func hint(_ s: Sneaker, _ owned: Bool) -> String {
        if owned { return "You wear these. \(p.save.steps.formatted()) steps so far." }
        switch s.key {
        case .free: return ""
        case .level(let n): return "Reach level \(n). You are level \(p.level)."
        case .stars(let n): return "Collect \(n) stars. You have \(p.stars)."
        case .streak(let n): return "Play \(n) days in a row."
        case .pro: return "These come with Pro."
        }
    }
}
