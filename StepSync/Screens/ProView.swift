import StoreKit
import SwiftUI

struct ProView: View {
    @State private var store = Store.shared
    @State private var picked = Store.yearly
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let look = Director.shared.world.look
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    Text("Step Sync Pro").title(44).frame(maxWidth: 200, alignment: .leading).padding(.top, 34)
                    HStack(spacing: 8) {
                        Sole(id: "gold", width: 52).foregroundStyle(Color(look.left)).rotationEffect(.degrees(-7))
                        Sole(id: "prism", width: 52, foot: .right).foregroundStyle(Color(look.right)).rotationEffect(.degrees(7)).padding(.top, 26)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 26)
                }
                .padding(.bottom, 18)
                ForEach(["As many songs a day as you like", "All eight floors of the tour", "Every song in the game", "Any number of your own songs", "Solid Gold and Prism shoes"], id: \.self) { text in
                    Rule().opacity(0.14)
                    Text(text).font(.strong(18)).padding(.vertical, 11)
                }
                VStack(alignment: .leading, spacing: 10) {
                    if store.pro {
                        Text("You have Pro. Thank you!").font(.strong(21))
                    } else if store.products.isEmpty {
                        if store.loading { Text("Getting the prices") } else {
                            Text(store.problem ?? "Pro is not for sale yet. Until then everything is open.")
                            Word("Try again", strong: true, line: true) { Task { await store.load() } }
                        }
                    } else {
                        ForEach(store.products) { p in
                            let on = picked == p.id
                            Button { picked = p.id; Haptics.select() } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(name(p)).font(.strong(18))
                                        Text(text(p)).font(.plain(15))
                                    }
                                    Spacer()
                                    Text(p.displayPrice).font(.strong(20))
                                }
                                .foregroundStyle(on ? Color.white : .ink).padding(.horizontal, 16).frame(minHeight: 60)
                                .background { if on { RoundedRectangle(cornerRadius: 6).fill(Color(look.right * 0.86 + World.Look.ink * 0.14)) } else { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.ink, lineWidth: 2) } }
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                        }
                        MainButton(busy ? "One moment" : "Get Pro") {
                            guard !busy, let p = store.products.first(where: { $0.id == picked }) else { return }
                            busy = true
                            Task {
                                if await store.buy(p) { dismiss() }
                                busy = false
                            }
                        }
                        .padding(.top, 4)
                        if let t = store.problem { Text(t).font(.plain(15)) }
                    }
                }
                .padding(.top, 16)
                Word("Restore purchases", strong: true, line: true) { Task { await store.restore() } }.padding(.top, 6)
                Text("Subscriptions renew on their own until you cancel, at least 24 hours before the period ends, in your Apple Account settings. [Terms](https://projects.mamar.site/stepsync/terms.html) and [Privacy](https://projects.mamar.site/stepsync/privacy.html)").font(.plain(14)).padding(.top, 6)
            }
            .padding(.horizontal, 24).padding(.bottom, 30)
        }
        .task { await store.load() }
    }
    private func name(_ p: Product) -> String { p.id == Store.monthly ? "Monthly" : p.id == Store.yearly ? "Yearly" : "Forever" }
    private func text(_ p: Product) -> String { p.id == Store.monthly ? "per month" : p.id == Store.yearly ? "per year" : "pay once, no subscription" }
}
