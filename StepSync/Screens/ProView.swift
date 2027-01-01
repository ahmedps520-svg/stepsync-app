import StoreKit
import SwiftUI

struct ProView: View {
    @State private var store = Store.shared
    @State private var picked = Store.yearly
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "crown.fill").font(.system(size: 52, weight: .black)).foregroundStyle(LinearGradient(colors: [.white, .gold, .orange], startPoint: .top, endPoint: .bottom)).glow(.gold, 22).padding(.top, 40)
                Text("STEP SYNC PRO").font(.wide(28)).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 15) {
                    point("infinity", "As many songs a day as you like")
                    point("globe", "All eight worlds of the tour")
                    point("music.note.list", "Every song in the game")
                    point("square.and.arrow.down.fill", "Any number of your own songs")
                    point("shoe.2.fill", "The gold and the prism shoes")
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(20).background(.white.opacity(0.07), in: .rect(cornerRadius: 26))
                if store.pro {
                    Label("Pro is active. Thank you!", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(Color.mint)
                } else if store.products.isEmpty {
                    if store.loading { ProgressView() } else {
                        Text(store.problem ?? "Pro is not for sale yet. Until then everything is open.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button("Try again") { Task { await store.load() } }.font(.headline)
                    }
                } else {
                    VStack(spacing: 9) {
                        ForEach(store.products) { p in
                            Button { picked = p.id; Haptics.select() } label: {
                                HStack {
                                    Image(systemName: picked == p.id ? "largecircle.fill.circle" : "circle").foregroundStyle(picked == p.id ? Color.gold : .secondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(name(p)).font(.headline.weight(.heavy))
                                        Text(text(p)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(p.displayPrice).font(.wide(16))
                                }
                                .padding(15).background(.white.opacity(picked == p.id ? 0.14 : 0.06), in: .rect(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(picked == p.id ? Color.gold : .clear, lineWidth: 2))
                            }
                            .buttonStyle(Press(depth: 0.97)).accessibilityAddTraits(picked == p.id ? .isSelected : [])
                        }
                    }
                    BigButton(title: busy ? "ONE MOMENT…" : "GET PRO", style: AnyShapeStyle(LinearGradient(colors: [.gold, .orange], startPoint: .top, endPoint: .bottom)), text: .ink) {
                        guard !busy, let p = store.products.first(where: { $0.id == picked }) else { return }
                        busy = true
                        Task {
                            if await store.buy(p) { dismiss() }
                            busy = false
                        }
                    }
                    if let t = store.problem { Text(t).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center) }
                }
                Button("Restore purchases") { Task { await store.restore() } }.font(.subheadline.weight(.bold))
                Text("Subscriptions renew automatically until you cancel, at least 24 hours before the period ends, in your Apple Account settings. [Terms](https://projects.mamar.site/stepsync/terms.html) · [Privacy](https://projects.mamar.site/stepsync/privacy.html)").font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(22)
        }
        .task { await store.load() }
    }
    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.headline.weight(.black)).foregroundStyle(.sync).frame(width: 30)
            Text(text).font(.subheadline.weight(.semibold))
        }
    }
    private func name(_ p: Product) -> String { p.id == Store.monthly ? "Monthly" : p.id == Store.yearly ? "Yearly" : "Forever" }
    private func text(_ p: Product) -> String { p.id == Store.monthly ? "per month" : p.id == Store.yearly ? "per year" : "pay once, no subscription" }
}
