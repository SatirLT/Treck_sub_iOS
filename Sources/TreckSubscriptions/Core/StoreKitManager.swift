import Foundation
import StoreKit

// MARK: - StoreKit Manager

/// Manages all StoreKit 2 operations: product fetching, purchasing, and subscription status.
@available(iOS 15.0, *)
@MainActor
public final class StoreKitManager: ObservableObject {

    // MARK: - Published State

    @Published public private(set) var products: [SubscriptionProduct] = []
    @Published public private(set) var purchasedProductIDs: Set<String> = []
    @Published public private(set) var subscriptionInfos: [String: SubscriptionInfo] = [:]
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var lastError: StoreKitError?

    // MARK: - Private

    private let productIDs: [String]
    private var rawProducts: [Product] = []
    private var transactionObserver: Task<Void, Never>?
    private weak var analyticsTracker: AnalyticsTracker?

    // MARK: - Init

    public init(productIDs: [String], analyticsTracker: AnalyticsTracker? = nil) {
        self.productIDs = productIDs
        self.analyticsTracker = analyticsTracker
    }

    deinit {
        transactionObserver?.cancel()
    }

    // MARK: - Setup

    public func start() {
        startTransactionObserver()
        Task { await loadProducts() }
        Task { await updateSubscriptionStatus() }
    }

    // MARK: - Load Products

    public func loadProducts() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let skProducts = try await Product.products(for: productIDs)
            self.rawProducts = skProducts.sorted { $0.price < $1.price }
            self.products = skProducts.map { SubscriptionProduct(from: $0) }
                                      .sorted { ($0.price) < ($1.price) }

            analyticsTracker?.track(
                type: .productsFetched,
                properties: EventProperties(customAttributes: [
                    "count": "\(skProducts.count)",
                    "productIDs": productIDs.joined(separator: ",")
                ])
            )
        } catch {
            self.lastError = .productLoadFailed(error.localizedDescription)
        }
    }

    // MARK: - Purchase

    public func purchase(_ product: SubscriptionProduct) async throws -> PurchaseResult {
        guard let skProduct = rawProducts.first(where: { $0.id == product.id }) else {
            throw StoreKitError.productNotFound(product.id)
        }
        return try await purchase(skProduct: skProduct)
    }

    public func purchase(productID: String) async throws -> PurchaseResult {
        guard let skProduct = rawProducts.first(where: { $0.id == productID }) else {
            throw StoreKitError.productNotFound(productID)
        }
        return try await purchase(skProduct: skProduct)
    }

    private func purchase(skProduct: Product) async throws -> PurchaseResult {
        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await skProduct.purchase()

            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await updateSubscriptionStatus()
                await transaction.finish()

                let info = buildSubscriptionInfo(from: transaction, autoRenew: true, state: .subscribed)
                let properties = eventProperties(from: transaction, product: skProduct, info: info)

                let eventType: AnalyticsEventType = info?.isInTrialPeriod == true ? .trialStarted : .subscriptionStarted
                analyticsTracker?.track(type: eventType, properties: properties, jws: verification.jwsRepresentation)

                return .purchased(info)

            case .userCancelled:
                analyticsTracker?.track(
                    type: .paywallDismissed,
                    properties: EventProperties(productID: skProduct.id)
                )
                return .cancelled

            case .pending:
                analyticsTracker?.track(
                    type: .purchasePending,
                    properties: EventProperties(productID: skProduct.id)
                )
                return .pending

            @unknown default:
                return .unknown
            }
        } catch {
            let props = EventProperties(
                productID: skProduct.id,
                errorCode: (error as? StoreKitError).map { "\($0)" },
                errorDescription: error.localizedDescription
            )
            analyticsTracker?.track(type: .purchaseFailed, properties: props)
            self.lastError = .purchaseFailed(error.localizedDescription)
            throw StoreKitError.purchaseFailed(error.localizedDescription)
        }
    }

    // MARK: - Restore

    public func restorePurchases() async throws {
        isLoading = true
        defer { isLoading = false }

        analyticsTracker?.track(type: .restorePurchaseTapped, properties: EventProperties())

        do {
            try await AppStore.sync()
            await updateSubscriptionStatus()

            // Track restored subscriptions
            for (_, info) in subscriptionInfos where info.isActive {
                analyticsTracker?.track(
                    type: .subscriptionRestored,
                    properties: EventProperties(
                        productID: info.id,
                        originalTransactionID: "\(info.originalTransactionID)",
                        transactionID: "\(info.transactionID)",
                        expirationDate: info.expirationDate
                    )
                )
            }
        } catch {
            throw StoreKitError.restoreFailed(error.localizedDescription)
        }
    }

    // MARK: - Subscription Status

    public func updateSubscriptionStatus() async {
        var purchased = Set<String>()
        var infos = [String: SubscriptionInfo]()

        for await result in Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result) else { continue }

            if let subscription = rawProducts.first(where: { $0.id == transaction.productID })?.subscription {
                let statuses = (try? await subscription.status) ?? []
                for status in statuses {
                    let autoRenew = (try? status.renewalInfo.payloadValue.willAutoRenew) ?? false
                    let subState = mapSubscriptionState(status.state)
                    if let info = buildSubscriptionInfo(from: transaction, autoRenew: autoRenew, state: subState) {
                        infos[transaction.productID] = info
                        if info.isActive {
                            purchased.insert(transaction.productID)
                        }
                    }
                }
            } else {
                // Non-subscription (consumable / non-consumable)
                purchased.insert(transaction.productID)
            }
        }

        self.purchasedProductIDs = purchased
        self.subscriptionInfos = infos
    }

    // MARK: - Active Subscription

    public var activeSubscription: SubscriptionInfo? {
        subscriptionInfos.values.first { $0.isActive }
    }

    public var isSubscribed: Bool {
        !purchasedProductIDs.isEmpty
    }

    // MARK: - Transaction Observer

    private func startTransactionObserver() {
        transactionObserver = Task(priority: .background) { [weak self] in
            for await result in Transaction.updates {
                await self?.handleTransactionUpdate(result)
            }
        }
    }

    private func handleTransactionUpdate(_ result: VerificationResult<Transaction>) async {
        guard let transaction = try? checkVerified(result) else { return }

        await updateSubscriptionStatus()
        let info = subscriptionInfos[transaction.productID]

        // Detect event type from transaction state
        if transaction.revocationDate != nil {
            analyticsTracker?.track(
                type: .subscriptionRevoked,
                properties: EventProperties(
                    productID: transaction.productID,
                    originalTransactionID: "\(transaction.originalID)",
                    transactionID: "\(transaction.id)",
                    cancellationDate: transaction.revocationDate,
                    errorCode: transaction.revocationReason.map { "\($0.rawValue)" }
                ),
                jws: result.jwsRepresentation
            )
        } else if let expiry = transaction.expirationDate, expiry < Date() {
            analyticsTracker?.track(
                type: .subscriptionExpired,
                properties: EventProperties(
                    productID: transaction.productID,
                    originalTransactionID: "\(transaction.originalID)",
                    expirationDate: expiry
                ),
                jws: result.jwsRepresentation
            )
        } else {
            // Renewal
            let product = rawProducts.first { $0.id == transaction.productID }
            let props = eventProperties(from: transaction, product: product, info: info)
            analyticsTracker?.track(type: .subscriptionRenewed, properties: props, jws: result.jwsRepresentation)
        }

        await transaction.finish()
    }

    // MARK: - Helpers

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error):
            throw StoreKitError.failedVerification(error.localizedDescription)
        case .verified(let value):
            return value
        }
    }

    private func mapSubscriptionState(_ state: Product.SubscriptionInfo.RenewalState) -> SubscriptionInfo.SubscriptionState {
        switch state {
        case .subscribed:       return .subscribed
        case .expired:          return .expired
        case .inBillingRetryPeriod: return .inBillingRetry
        case .inGracePeriod:    return .inGracePeriod
        case .revoked:          return .revoked
        default:                return .expired
        }
    }

    private func buildSubscriptionInfo(
        from transaction: Transaction,
        autoRenew: Bool,
        state: SubscriptionInfo.SubscriptionState
    ) -> SubscriptionInfo? {
        return SubscriptionInfo(
            verifiedTransaction: transaction,
            autoRenew: autoRenew,
            subscriptionState: state
        )
    }

    private func eventProperties(
        from transaction: Transaction,
        product: Product?,
        info: SubscriptionInfo?
    ) -> EventProperties {
        EventProperties(
            productID: transaction.productID,
            originalTransactionID: "\(transaction.originalID)",
            transactionID: "\(transaction.id)",
            price: product?.price,
            currencyCode: product.map { $0.priceFormatStyle.currencyCode },
            localizedPrice: product?.displayPrice,
            isTrialPeriod: info?.isInTrialPeriod,
            isIntroOfferPeriod: info?.isInIntroOfferPeriod,
            offerID: transaction.offerID,
            purchaseDate: transaction.purchaseDate,
            expirationDate: transaction.expirationDate
        )
    }
}

// MARK: - Purchase Result

public enum PurchaseResult: Sendable {
    case purchased(SubscriptionInfo?)
    case cancelled
    case pending
    case unknown
}

// MARK: - StoreKit Error

public enum StoreKitError: LocalizedError, Sendable {
    case productNotFound(String)
    case productLoadFailed(String)
    case purchaseFailed(String)
    case failedVerification(String)
    case restoreFailed(String)
    case unknown(String)

    public var errorDescription: String? {
        switch self {
        case .productNotFound(let id):    return "Product not found: \(id)"
        case .productLoadFailed(let m):   return "Failed to load products: \(m)"
        case .purchaseFailed(let m):      return "Purchase failed: \(m)"
        case .failedVerification(let m):  return "Transaction verification failed: \(m)"
        case .restoreFailed(let m):       return "Restore failed: \(m)"
        case .unknown(let m):             return "Unknown error: \(m)"
        }
    }
}

// MARK: - JWS on VerificationResult

@available(iOS 15.0, *)
private extension VerificationResult {
    var jwsRepresentation: String? {
        switch self {
        case .verified:   return nil // We need the raw JWS — pass it separately from outside if needed
        case .unverified: return nil
        }
    }
}
