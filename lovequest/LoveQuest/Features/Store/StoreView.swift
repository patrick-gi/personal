import SwiftUI
import StoreKit
import LoveQuestCore

/// Premium store: localized prices from StoreKit, exact entitlements, overlap notices and Restore Purchases.
struct StoreView: View {
    @Environment(AppModel.self) private var app
    @State private var pendingConfirmation: StoreProduct?

    private var purchases: PurchaseManager { app.purchases }

    var body: some View {
        List {
            introSection
            productsSection
            restoreSection
        }
        .scrollContentBackground(.hidden)
        .lqScreenBackground()
        .navigationTitle("Premium")
        .refreshable { await purchases.loadProducts() }
        .task { if purchases.products.isEmpty { await purchases.loadProducts() } }
        .confirmationDialog(confirmationTitle, isPresented: confirmationShown, titleVisibility: .visible) {
            if let item = pendingConfirmation, !purchases.policy.isFullyCovered(item) {
                Button("Buy anyway") { Task { await purchases.purchase(item) } }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert(purchaseAlertTitle ?? "", isPresented: purchaseAlertShown, presenting: purchases.lastPurchaseOutcome) { _ in
            Button("OK", role: .cancel) {}
        } message: { (outcome: PurchaseManager.PurchaseOutcome) in
            Text(message(for: outcome))
        }
        .alert(restoreAlertTitle ?? "", isPresented: restoreAlertShown, presenting: purchases.lastRestoreOutcome) { _ in
            Button("OK", role: .cancel) {}
        } message: { outcome in
            Text(message(for: outcome))
        }
    }

    @ViewBuilder private var introSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Every game includes free cards. Premium packs are one-time purchases, not subscriptions.")
                    .foregroundStyle(Theme.secondaryText)
                if !app.connectivity.isOnline {
                    Label("You're offline. Purchased content still works; connect to buy or restore.", systemImage: "wifi.slash")
                        .font(.footnote)
                        .foregroundStyle(Theme.primaryText)
                }
            }
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder private var productsSection: some View {
        Section {
            ForEach(StoreProduct.allCases) { item in
                ProductRow(item: item,
                           product: purchases.product(for: item),
                           owned: purchases.owns(item),
                           covered: purchases.policy.isFullyCovered(item),
                           isPurchasing: purchases.purchaseInProgress == item,
                           notice: purchases.policy.overlapNotice(for: item)) {
                    buy(item)
                }
            }
            if purchases.isLoadingProducts {
                HStack { ProgressView(); Text("Loading prices…") }
            } else if let error = purchases.productLoadError {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error).foregroundStyle(Theme.secondaryText)
                    Button("Try again") { Task { await purchases.loadProducts() } }
                }
            }
        } footer: {
            Text("The All-Access Bundle includes the core library, both expansions and the full 30 Days of Love. It covers launch content only; we'll always say clearly whether any future pack is included. Prices are shown in your local currency by the App Store.")
        }
    }

    @ViewBuilder private var restoreSection: some View {
        Section {
            Button {
                Task { await purchases.restorePurchases() }
            } label: {
                HStack {
                    Text("Restore Purchases")
                    if purchases.isRestoring { Spacer(); ProgressView() }
                }
            }
            .disabled(purchases.isRestoring)
            .accessibilityIdentifier("restorePurchases")
        } footer: {
            Text("Purchases are tied to your Apple Account and can be restored on any of your devices. Payments are handled by Apple; LoveQuest never sees your card details.")
        }
    }

    private func buy(_ item: StoreProduct) {
        if purchases.policy.overlapNotice(for: item) != nil {
            pendingConfirmation = item
        } else {
            Task { await purchases.purchase(item) }
        }
    }

    private var confirmationTitle: String {
        guard let item = pendingConfirmation else { return "" }
        return purchases.policy.overlapNotice(for: item) ?? ""
    }

    private var confirmationShown: Binding<Bool> {
        Binding(get: { pendingConfirmation != nil }, set: { if !$0 { pendingConfirmation = nil } })
    }

    private var purchaseAlertShown: Binding<Bool> {
        Binding(get: { purchaseAlertTitle != nil }, set: { if !$0 { purchases.lastPurchaseOutcome = nil } })
    }

    private var restoreAlertShown: Binding<Bool> {
        Binding(get: { restoreAlertTitle != nil }, set: { if !$0 { purchases.lastRestoreOutcome = nil } })
    }

    private var purchaseAlertTitle: String? {
        switch purchases.lastPurchaseOutcome {
        case .purchased?: return "Unlocked"
        case .pending?: return "Purchase pending"
        case .failed?: return "Purchase not completed"
        case .cancelled?, nil: return nil   // Cancelling needs no alert.
        }
    }

    private func message(for outcome: PurchaseManager.PurchaseOutcome) -> String {
        switch outcome {
        case .purchased(let item): return "\(item.displayName) is ready to play. Enjoy!"
        case .pending: return "Your purchase is waiting for approval. It will unlock automatically once approved."
        case .failed(let reason): return reason
        case .cancelled: return ""
        }
    }

    private var restoreAlertTitle: String? {
        switch purchases.lastRestoreOutcome {
        case .restored?: return "Purchases restored"
        case .nothingToRestore?: return "Nothing to restore"
        case .failed?: return "Restore not completed"
        case nil: return nil
        }
    }

    private func message(for outcome: PurchaseManager.RestoreOutcome) -> String {
        switch outcome {
        case .restored(let count): return "\(count) purchase\(count == 1 ? "" : "s") restored."
        case .nothingToRestore: return "We didn't find any LoveQuest purchases for this Apple Account."
        case .failed(let reason): return reason
        }
    }
}

private struct ProductRow: View {
    let item: StoreProduct
    let product: Product?
    let owned: Bool
    let covered: Bool
    let isPurchasing: Bool
    let notice: String?
    let onBuy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.displayName)
                    .font(.headline)
                    .foregroundStyle(Theme.primaryText)
                Spacer()
                if owned || covered {
                    Label(owned ? "Owned" : "Included", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.highlight)
                } else if isPurchasing {
                    ProgressView()
                } else if let product {
                    Button(product.displayPrice, action: onBuy)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .accessibilityLabel("Buy \(item.displayName) for \(product.displayPrice)")
                        .accessibilityIdentifier("buy_\(item.rawValue)")
                }
            }
            Text(item.entitlementDescription)
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
            if let notice, !owned, !covered {
                Text(notice)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
            }
        }
        .padding(.vertical, 6)
    }
}
