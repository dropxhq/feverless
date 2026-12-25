import Observation
import StoreKit

enum ProFeature: Hashable {
    case historicalTrends
    case multipleChildren
}

enum ProPlan: String, CaseIterable {
    case current = "top.dropx.feverless.pro.current"
    case lifetime = "top.dropx.feverless.pro"

    var title: String {
        switch self {
        case .current: "现有功能版"
        case .lifetime: "全功能版"
        }
    }

    func includes(_ feature: ProFeature) -> Bool {
        // Keep the current plan's feature list fixed as new paid features are added.
        self == .lifetime || Self.currentFeatures.contains(feature)
    }

    private static let currentFeatures: Set<ProFeature> = [.historicalTrends, .multipleChildren]
}

@MainActor
@Observable
final class ProPurchaseStore {
    private(set) var products: [ProPlan: Product] = [:]
    private(set) var activePlan: ProPlan?
    private(set) var isCheckingEntitlement = true
    private(set) var isLoadingProduct = false
    private(set) var isProcessing = false
    private(set) var message: String?

    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private var entitlementRefresh = 0

    init() {
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self,
                      case .verified(let transaction) = result,
                      ProPlan(rawValue: transaction.productID) != nil else { continue }
                await self.apply(transaction)
            }
        }
    }

    deinit {
        updates?.cancel()
    }

    func hasAccess(to feature: ProFeature) -> Bool {
        activePlan?.includes(feature) == true
    }

    func canAddChild(existingCount: Int) -> Bool {
        existingCount == 0 || hasAccess(to: .multipleChildren)
    }

    func canBuy(_ plan: ProPlan) -> Bool {
        activePlan != .lifetime && activePlan != plan
    }

    func refreshEntitlement() async {
        entitlementRefresh += 1
        let refresh = entitlementRefresh
        var plan: ProPlan?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil,
                  let verifiedPlan = ProPlan(rawValue: transaction.productID) else { continue }
            plan = verifiedPlan
            if verifiedPlan == .lifetime { break }
        }

        // A more recent refresh may have started while StoreKit yielded the transaction.
        guard refresh == entitlementRefresh, !Task.isCancelled else { return }
        if activePlan != plan {
            message = nil
        }
        activePlan = plan
        isCheckingEntitlement = false
    }

    var hasMissingProducts: Bool {
        ProPlan.allCases.contains { canBuy($0) && products[$0] == nil }
    }

    func loadProducts() async {
        guard hasMissingProducts, !isLoadingProduct else { return }
        isLoadingProduct = true
        defer { isLoadingProduct = false }

        let missingPlans = ProPlan.allCases.filter { canBuy($0) && products[$0] == nil }
        guard let offers = try? await Product.products(for: missingPlans.map(\.rawValue)) else { return }
        for product in offers where product.type == .nonConsumable {
            guard let plan = ProPlan(rawValue: product.id) else { continue }
            products[plan] = product
        }
    }

    func buy(_ plan: ProPlan, using purchase: (Product) async throws -> Product.PurchaseResult) async {
        guard let product = products[plan], canBuy(plan), !isProcessing, !isCheckingEntitlement else { return }
        isProcessing = true
        message = nil
        defer { isProcessing = false }

        do {
            switch try await purchase(product) {
            case .success(let result):
                guard case .verified(let transaction) = result, transaction.productID == plan.rawValue else {
                    message = "无法验证购买，请尝试恢复购买。"
                    return
                }
                await apply(transaction)
            case .pending:
                message = "购买正在等待批准，批准后会自动解锁。"
            case .userCancelled:
                break
            @unknown default:
                message = "暂时无法确认购买状态，请尝试恢复购买。"
            }
        } catch {
            message = "购买未完成，请稍后重试。"
        }
    }

    func restorePurchases() async {
        guard !isProcessing else { return }
        isProcessing = true
        message = nil
        defer { isProcessing = false }

        do {
            try await AppStore.sync()
            await refreshEntitlement()
            if activePlan == nil {
                message = "当前 App Store 账户没有可恢复的 Feverless Pro 购买。"
            }
        } catch {
            message = "暂时无法恢复购买，请稍后重试。"
        }
    }

    private func apply(_ transaction: Transaction) async {
        await refreshEntitlement()
        await transaction.finish()
    }
}
