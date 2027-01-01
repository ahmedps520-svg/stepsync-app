import Foundation
import Observation
import StoreKit

/// Step Sync Pro, through the App Store.
@MainActor @Observable
final class Store {
    static let shared = Store()
    static let monthly = "site.mamar.stepsync.pro.monthly", yearly = "site.mamar.stepsync.pro.yearly", lifetime = "site.mamar.stepsync.pro.lifetime"

    private(set) var products: [Product] = []
    private(set) var pro: Bool
    private(set) var loading = false
    /// Nothing is for sale yet, so nothing is locked either.
    private(set) var closed: Bool
    var problem: String?
    @ObservationIgnored private var updates: Task<Void, Never>?

    private init() {
        pro = UserDefaults.standard.bool(forKey: "pro")
        closed = UserDefaults.standard.bool(forKey: "closed")
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let t) = update { await t.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await load()
        }
    }
    /// Whether the free limits do not apply.
    var unlimited: Bool { pro || closed }

    func load() async {
        guard products.isEmpty, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let found = try await Product.products(for: [Self.yearly, Self.monthly, Self.lifetime])
            let order = [Self.yearly, Self.monthly, Self.lifetime]
            products = found.sorted { order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)! }
            closed = found.isEmpty
            UserDefaults.standard.set(closed, forKey: "closed")
            problem = nil
        } catch { problem = "The App Store does not answer. Check your connection and try again." }
    }
    func refresh() async {
        var has = false
        for await entry in Transaction.currentEntitlements {
            if case .verified(let t) = entry, t.revocationDate == nil { has = true }
        }
        pro = has
        UserDefaults.standard.set(has, forKey: "pro")
    }
    /// Returns whether Pro is active now.
    func buy(_ product: Product) async -> Bool {
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else {
                    problem = "The App Store could not confirm this purchase."
                    return false
                }
                await t.finish()
                await refresh()
                return pro
            case .pending:
                problem = "This purchase waits for approval. Pro starts as soon as it is approved."
                return false
            default: return false
            }
        } catch {
            problem = error.localizedDescription
            return false
        }
    }
    func restore() async {
        do {
            try await AppStore.sync()
            await refresh()
            problem = pro ? nil : "No purchase of Step Sync Pro was found for this Apple Account."
        } catch StoreKitError.userCancelled {} catch { problem = error.localizedDescription }
    }
}
