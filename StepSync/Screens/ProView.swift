import StoreKit
import SwiftUI

struct ProView: View {
    @State private var store = Store.shared
    @State private var picked = Store.yearly
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Title(title: "Step Sync Pro")
                HStack(spacing: 30) {
                    ShoePicture(id: "gold", width: 88).rotationEffect(.degrees(-8))
                    ShoePicture(id: "prism", width: 88).rotationEffect(.degrees(8))
                }
                .frame(maxWidth: .infinity).padding(.vertical, 14).plate(Color(hex: 0x3a1d78), top: Color(hex: 0x7a5be0)).padding(.bottom, 22)
                ForEach(["As many songs a day as you like", "All eight places of the tour", "Every song in the game", "Any number of your own songs", "One free continue a day when you lose", "Solid Gold and Prism shoes"], id: \.self) { text in
                    HStack(spacing: 14) {
                        Icon(.check).fill(Color(hex: 0x54d97a)).frame(width: 22, height: 22)
                        Text(text).font(.text(23))
                    }
                    .padding(.vertical, 5)
                }
                VStack(alignment: .leading, spacing: 16) {
                    if store.pro {
                        Text("You have Pro. Thank you!").font(.text(24))
                    } else if store.products.isEmpty {
                        if store.loading { Text("Getting the prices") } else {
                            Text(store.problem ?? "Pro is not for sale yet. Until then everything is open.")
                            Word("Try again") { Task { await store.load() } }
                        }
                    } else {
                        ForEach(store.products) { p in
                            let on = picked == p.id
                            Button { picked = p.id; Haptics.select() } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(name(p)).font(.text(24))
                                        Text(text(p)).font(.text(18)).foregroundStyle(on ? Color(hex: 0x5a4788) : .soft)
                                    }
                                    Spacer()
                                    Text(p.displayPrice).font(.text(26))
                                }
                                .foregroundStyle(on ? Color(hex: 0x2b0f2e) : .white).padding(.horizontal, 16).padding(.vertical, 9).frame(minHeight: 62).plate(on ? .white : .panel, top: on ? .white : .raised, bottom: on ? .soft : .low)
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
                        if let t = store.problem { Text(t).foregroundStyle(Color.bad) }
                    }
                }
                .padding(.top, 20)
                Word("Restore purchases") { Task { await store.restore() } }.padding(.top, 6)
                Text("Subscriptions renew on their own until you cancel, at least 24 hours before the period ends, in your Apple Account settings. [Terms](https://projects.mamar.site/stepsync/terms.html) and [Privacy](https://projects.mamar.site/stepsync/privacy.html)").font(.text(17)).foregroundStyle(Color.soft).padding(.top, 6)
            }
            .padding(.horizontal, 24).padding(.bottom, 30)
        }
        .task { await store.load() }
    }
    private func name(_ p: Product) -> String { p.id == Store.monthly ? "Monthly" : p.id == Store.yearly ? "Yearly" : "Forever" }
    private func text(_ p: Product) -> String { p.id == Store.monthly ? "per month" : p.id == Store.yearly ? "per year" : "pay once, no subscription" }
}
