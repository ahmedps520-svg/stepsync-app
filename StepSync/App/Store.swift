import Foundation
import Observation
import StoreKit

/// Step Sync Pro and continues, through the App Store.
@MainActor @Observable
final class Store {
    static let shared = Store()
    static let monthly = "site.mamar.stepsync.pro.monthly", yearly = "site.mamar.stepsync.pro.yearly", lifetime = "site.mamar.stepsync.pro.lifetime"
    static let again = "site.mamar.stepsync.continue"

    /// The ways to get Pro.
    private(set) var products: [Product] = []
    /// One continue after a lost song.
    private(set) var again: Product?
    /// Continues that are paid for but not used yet, for example because the
    /// phone rang or a parent had to approve first.
    private(set) var kept = UserDefaults.standard.integer(forKey: "continues")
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
                if case .verified(let t) = update { await self?.take(t) }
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
            let order = [Self.yearly, Self.monthly, Self.lifetime]
            let found = try await Product.products(for: order + [Self.again])
            again = found.first { $0.id == Self.again }
            products = order.compactMap { id in found.first { $0.id == id } }
            closed = products.isEmpty
            UserDefaults.standard.set(closed, forKey: "closed")
            problem = nil
        } catch { problem = "The App Store does not answer. Check your connection and try again." }
    }
    func refresh() async {
        var has = false
        for await entry in Transaction.currentEntitlements {
            if case .verified(let t) = entry, t.revocationDate == nil, t.productID != Self.again { has = true }
        }
        pro = has
        UserDefaults.standard.set(has, forKey: "pro")
    }
    /// Writes a purchase down and only then tells Apple that it has arrived, so
    /// that none gets lost. Apple may send the same one twice.
    private func take(_ t: Transaction) async {
        let store = UserDefaults.standard, id = String(t.id)
        var counted = store.stringArray(forKey: "continueIDs") ?? []
        if t.productID == Self.again, t.revocationDate == nil, !counted.contains(id) {
            counted.append(id)
            kept += 1
            store.set(kept, forKey: "continues")
            store.set(Array(counted.suffix(100)), forKey: "continueIDs")
        }
        await t.finish()
    }

    // MARK: - Going on after a lost song

    enum Offer: Equatable {
        case kept  // already paid for
        case free  // today's, with Pro
        case paid(String)  // the price
    }
    /// For the tests in the simulator, which has no shop.
    @ObservationIgnored var pretended: String?
    func offer() -> Offer? {
        if let pretended { return .paid(pretended) }
        if kept > 0 { return .kept }
        if unlimited, !Profile.shared.usedContinue { return .free }
        return again.map { .paid($0.displayPrice) }
    }
    /// Returns whether there is a continue to use now.
    func buyContinue() async -> Bool {
        if pretended != nil {
            // A shop that does not answer for a while.
            try? await Task.sleep(for: .seconds(30))
            return false
        }
        guard let again else { return false }
        problem = nil
        do {
            switch try await again.purchase() {
            case .success(.verified(let t)):
                await take(t)
                return true
            case .success: problem = "The App Store could not confirm this purchase."
            case .pending: problem = "This purchase waits for approval. Then you can use it for the next song you lose."
            default: break
            }
        } catch { problem = error.localizedDescription }
        return false
    }
    func useContinue() -> Bool {
        guard kept > 0 else { return false }
        kept -= 1
        UserDefaults.standard.set(kept, forKey: "continues")
        return true
    }

    // MARK: - Pro

    /// Returns whether Pro is active now.
    func buy(_ product: Product) async -> Bool {
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else {
                    problem = "The App Store could not confirm this purchase."
                    return false
                }
                await take(t)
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
