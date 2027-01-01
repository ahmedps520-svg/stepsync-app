import SwiftUI

struct LockerView: View {
    @State private var d = Director.shared
    @State private var at: String?
    private let p = Profile.shared

    var body: some View {
        let now = Shoes.named(at ?? p.save.sneaker), owned = owns(now)
        VStack(alignment: .leading, spacing: 0) {
            Header(title: "Shoes").padding(.horizontal, -24)
            Spacer(minLength: 120)
            Text(now.title).title(36)
            Text(hint(now, owned)).padding(.top, 5)
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(Shoes.all) { s in
                        Button {
                            Haptics.select()
                            Player.shared.effect(.tap, volume: 0.5)
                            at = s.id
                            d.show.sneaker = s.id
                            d.show.locked = !owns(s)
                            if owns(s) {
                                p.save.sneaker = s.id
                                p.store()
                            }
                        } label: {
                            Sole(id: s.id, width: 27).opacity(owns(s) ? 1 : 0.28).frame(width: 50, height: 94).overlay { if now.id == s.id { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.ink, lineWidth: 2.5) } }
                        }
                        .buttonStyle(Press()).accessibilityLabel("\(s.title)\(owns(s) ? "" : ", locked")").accessibilityAddTraits(now.id == s.id ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 24)
            }
            .scrollIndicators(.hidden).padding(.horizontal, -24).padding(.vertical, 18)
            if now.key == .pro, !owned { MainButton("See Pro") { d.sheet = .pro } } else { MainButton("Done") { d.back() } }
        }
        .padding(.horizontal, 24).padding(.bottom, 14)
        .onDisappear {
            d.show.sneaker = p.sneaker.id
            d.show.locked = false
        }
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
