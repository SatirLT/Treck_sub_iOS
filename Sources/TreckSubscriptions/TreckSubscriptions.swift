import Foundation
import StoreKit

// MARK: - TreckSubscriptions SDK
// Main entry point. Replaces Apphud with a fully self-hosted solution.
// Flow: StoreKit 2 → AnalyticsTracker → Your Server → Your Tracker/BI

@MainActor
public final class TreckSubscriptions: ObservableObject {

    // MARK: - Shared Instance

    public static var shared: TreckSubscriptions {
        guard let instance = _shared else {
            fatalError("TreckSubscriptions not configured. Call TreckSubscriptions.configure(...) first.")
        }
        return instance
    }
    private static var _shared: TreckSubscriptions?

    // MARK: - Public Components

    /// Manage StoreKit products, purchases, and subscription status
    public let storeKit: StoreKitManager

    /// Track and flush analytics events
    public let analytics: AnalyticsTracker

    /// Validate receipts / JWS with your server
    public let receiptValidator: ReceiptValidator

    /// HTTP client for server communication
    public let apiClient: APIClient

    // MARK: - Published State

    @Published public var isSubscribed: Bool = false
    @Published public var activeSubscription: SubscriptionInfo?

    // MARK: - Init

    private init(
        productIDs: [String],
        serverConfig: TreckServerConfig,
        userID: String?,
        analyticsConfig: AnalyticsTracker.Config
    ) {
        let client = APIClient(serverConfig: serverConfig)
        self.apiClient = client

        let tracker = AnalyticsTracker(
            serverConfig: serverConfig,
            apiClient: client,
            userID: userID,
            config: analyticsConfig
        )
        self.analytics = tracker

        let skManager = StoreKitManager(
            productIDs: productIDs,
            analyticsTracker: tracker
        )
        self.storeKit = skManager

        self.receiptValidator = ReceiptValidator(
            serverConfig: serverConfig,
            apiClient: client
        )
    }

    // MARK: - Configure

    /// Initialize the SDK. Call this in AppDelegate/App init before any purchases.
    ///
    /// - Parameters:
    ///   - productIDs: Your App Store subscription product IDs
    ///   - serverConfig: Your backend server configuration
    ///   - userID: Optional user identifier (can be set later via `setUserID`)
    ///   - analyticsConfig: Analytics tracker configuration
    ///
    /// Example:
    /// ```swift
    /// TreckSubscriptions.configure(
    ///     productIDs: ["com.app.monthly", "com.app.annual"],
    ///     serverConfig: TreckServerConfig(
    ///         baseURL: URL(string: "https://api.yourserver.com")!,
    ///         apiKey: "your-api-key"
    ///     )
    /// )
    /// ```
    @discardableResult
    public static func configure(
        productIDs: [String],
        serverConfig: TreckServerConfig,
        userID: String? = nil,
        analyticsConfig: AnalyticsTracker.Config = AnalyticsTracker.Config()
    ) -> TreckSubscriptions {
        let instance = TreckSubscriptions(
            productIDs: productIDs,
            serverConfig: serverConfig,
            userID: userID,
            analyticsConfig: analyticsConfig
        )
        _shared = instance
        instance.start()
        return instance
    }

    // MARK: - Start

    private func start() {
        storeKit.start()

        // Mirror storeKit state to top-level published properties
        Task { @MainActor [weak self] in
            guard let self else { return }
            // Initial sync
            self.isSubscribed = storeKit.isSubscribed
            self.activeSubscription = storeKit.activeSubscription

            // Watch for changes via Combine (simplified polling here)
            for await _ in NotificationCenter.default.notifications(named: UIApplicationDidBecomeActiveNotification) {
                await self.storeKit.updateSubscriptionStatus()
                self.isSubscribed = self.storeKit.isSubscribed
                self.activeSubscription = self.storeKit.activeSubscription
            }
        }
    }

    // MARK: - Public API

    /// Set or update the current user identifier.
    public func setUserID(_ userID: String) {
        analytics.userID = userID
    }

    /// Purchase a subscription by product ID.
    public func purchase(productID: String) async throws -> PurchaseResult {
        try await storeKit.purchase(productID: productID)
    }

    /// Restore previous purchases.
    public func restorePurchases() async throws {
        try await storeKit.restorePurchases()
    }

    /// Check if a specific product is currently active.
    public func isActive(productID: String) -> Bool {
        storeKit.purchasedProductIDs.contains(productID)
    }

    /// Get subscription info for a specific product.
    public func subscriptionInfo(for productID: String) -> SubscriptionInfo? {
        storeKit.subscriptionInfos[productID]
    }

    /// Track a custom paywall shown event.
    public func trackPaywallShown(id: String, placement: String? = nil) {
        analytics.trackPaywallShown(paywallID: id, placementID: placement)
    }

    /// Flush all pending analytics events immediately.
    public func flushAnalytics() async {
        await analytics.flush()
    }

    /// Force refresh subscription status from App Store.
    public func refreshSubscriptionStatus() async {
        await storeKit.updateSubscriptionStatus()
        isSubscribed = storeKit.isSubscribed
        activeSubscription = storeKit.activeSubscription
    }
}

// MARK: - Convenience

private let UIApplicationDidBecomeActiveNotification = Foundation.Notification.Name("UIApplicationDidBecomeActiveNotification")
