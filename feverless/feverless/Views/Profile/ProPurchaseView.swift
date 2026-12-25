import StoreKit
import SwiftUI

struct ProPurchaseView: View {
    @Environment(ProPurchaseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase

    let isSheet: Bool

    var body: some View {
        if isSheet {
            NavigationStack {
                purchaseForm
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { dismiss() }
                        }
                    }
            }
        } else {
            purchaseForm
        }
    }

    private var purchaseForm: some View {
        Form {
            Section("两档均包含") {
                Label("多儿童档案（免费版限 1 个）", systemImage: "person.2.fill")
                Label("发烧间隔趋势", systemImage: "chart.line.uptrend.xyaxis")
                Label("季节趋势", systemImage: "chart.bar.xaxis")
            }

            ForEach(ProPlan.allCases, id: \.self) { plan in
                planSection(plan)
            }

            Section {
                if store.isCheckingEntitlement {
                    ProgressView("正在检查购买状态…")
                }

                if store.isLoadingProduct {
                    ProgressView("正在获取价格…")
                } else if store.hasMissingProducts {
                    Button("重新获取价格") {
                        Task { await store.loadProducts() }
                    }
                }

                Button("恢复购买") {
                    Task { await store.restorePurchases() }
                }
                .disabled(store.isProcessing)

                if store.isProcessing {
                    ProgressView("正在处理…")
                }

                if let message = store.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Feverless Pro")
        .task(id: store.activePlan) { await store.loadProducts() }
    }

    private func planSection(_ plan: ProPlan) -> some View {
        Section(plan.title) {
            Text(plan == .current
                 ? "一次性买断上述功能。未来新增的付费功能需另行解锁。"
                 : "一次性买断上述功能及未来新增的全部付费功能。")
                .foregroundStyle(.secondary)

            if store.activePlan == plan {
                Label("已解锁", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if store.activePlan == .lifetime {
                Label("已包含在全功能版", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            } else if let product = store.products[plan] {
                if store.activePlan == .current && plan == .lifetime {
                    Text("另购全功能版将按下方标价收费。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button("一次性购买 · \(product.displayPrice)") {
                    Task { await store.buy(plan) { try await purchase($0) } }
                }
                .disabled(store.isProcessing || store.isCheckingEntitlement)
            } else if !store.isLoadingProduct && !store.isCheckingEntitlement {
                Text("价格暂不可用")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
