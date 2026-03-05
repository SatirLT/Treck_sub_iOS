// MARK: - Example Integration
// This file shows how to integrate TreckSubscriptions into your iOS app.
// Remove or copy relevant parts into your actual app.

/*

// ─────────────────────────────────────────────
// 1. App Entry Point (SwiftUI)
// ─────────────────────────────────────────────

import SwiftUI
import TreckSubscriptions

@main
struct MyApp: App {
    init() {
        // Configure once at app launch
        TreckSubscriptions.configure(
            productIDs: [
                "com.myapp.subscription.weekly",
                "com.myapp.subscription.monthly",
                "com.myapp.subscription.annual"
            ],
            serverConfig: TreckServerConfig(
                baseURL: URL(string: "https://api.yourserver.com")!,
                apiKey: "YOUR_API_KEY_HERE",
                eventsEndpoint: "/subscriptions/events",
                validateEndpoint: "/subscriptions/validate"
            ),
            userID: nil, // Set after user logs in via TreckSubscriptions.shared.setUserID("...")
            analyticsConfig: AnalyticsTracker.Config(
                flushInterval: 15,  // flush every 15 seconds
                batchSize: 20,
                debugLogging: true  // disable in production
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(TreckSubscriptions.shared)
        }
    }
}


// ─────────────────────────────────────────────
// 2. Paywall View
// ─────────────────────────────────────────────

import SwiftUI
import TreckSubscriptions

struct PaywallView: View {
    @EnvironmentObject var subscriptions: TreckSubscriptions
    @State private var isLoading = false
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Header
                    Image(systemName: "star.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.yellow)

                    Text("Unlock Premium")
                        .font(.largeTitle.bold())

                    // Products
                    ForEach(subscriptions.storeKit.products) { product in
                        ProductCard(product: product) {
                            await purchase(product: product)
                        }
                    }

                    // Restore button
                    Button("Restore Purchases") {
                        Task { try? await subscriptions.restorePurchases() }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Premium")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onAppear {
            // Track paywall shown
            subscriptions.trackPaywallShown(id: "main_paywall", placement: "onboarding")
        }
    }

    func purchase(product: SubscriptionProduct) async {
        isLoading = true
        errorMessage = nil

        do {
            let result = try await subscriptions.purchase(productID: product.id)
            switch result {
            case .purchased:
                dismiss()
            case .cancelled:
                break
            case .pending:
                errorMessage = "Purchase is pending approval"
            case .unknown:
                break
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

struct ProductCard: View {
    let product: SubscriptionProduct
    let onPurchase: () async -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    Text(product.displayName).font(.headline)
                    if let period = product.period {
                        Text("per \(period.displayName.lowercased())")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(product.displayPrice)
                    .font(.title3.bold())
            }

            if let intro = product.introductoryOffer {
                HStack {
                    if intro.type == .freeTrial {
                        Label("Free trial included", systemImage: "gift.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else {
                        Text("Intro offer: \(intro.displayPrice)")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Spacer()
                }
            }

            Button("Subscribe") {
                Task { await onPurchase() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}


// ─────────────────────────────────────────────
// 3. Home Screen - Check Subscription Status
// ─────────────────────────────────────────────

struct HomeView: View {
    @EnvironmentObject var subscriptions: TreckSubscriptions
    @State private var showPaywall = false

    var body: some View {
        VStack {
            if subscriptions.isSubscribed {
                Text("✅ Premium Active")
                    .foregroundStyle(.green)

                if let info = subscriptions.activeSubscription {
                    Text("Expires: \(info.expirationDate?.formatted() ?? "—")")
                        .font(.caption)
                }
            } else {
                Button("Upgrade to Premium") {
                    showPaywall = true
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
    }
}


// ─────────────────────────────────────────────
// 4. Admin Dashboard (for internal use)
// ─────────────────────────────────────────────

struct AdminView: View {
    var body: some View {
        SubscriptionDashboardView(
            apiClient: TreckSubscriptions.shared.apiClient,
            storeKitManager: TreckSubscriptions.shared.storeKit,
            analyticsTracker: TreckSubscriptions.shared.analytics
        )
    }
}


// ─────────────────────────────────────────────
// 5. Set User ID after login
// ─────────────────────────────────────────────

func onUserLoggedIn(userID: String) {
    Task { @MainActor in
        TreckSubscriptions.shared.setUserID(userID)
    }
}

*/
