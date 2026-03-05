import Foundation

// MARK: - Analytics Event Types

public enum AnalyticsEventType: String, Codable, Sendable, CaseIterable {
    // Purchase lifecycle
    case subscriptionStarted     = "subscription_started"
    case trialStarted            = "trial_started"
    case subscriptionRenewed     = "subscription_renewed"
    case subscriptionCancelled   = "subscription_cancelled"   // auto-renew disabled
    case subscriptionExpired     = "subscription_expired"
    case subscriptionRevoked     = "subscription_revoked"     // refund / revoked by Apple
    case subscriptionRestored    = "subscription_restored"
    case subscriptionUpgraded    = "subscription_upgraded"
    case subscriptionDowngraded  = "subscription_downgraded"
    case subscriptionPaused      = "subscription_paused"

    // Billing issues
    case billingIssue            = "billing_issue"
    case gracePeriodStarted      = "grace_period_started"
    case gracePeriodExpired      = "grace_period_expired"
    case billingRetryStarted     = "billing_retry_started"

    // Store events
    case productsFetched         = "products_fetched"
    case purchaseFailed          = "purchase_failed"
    case purchasePending         = "purchase_pending"
    case receiptValidated        = "receipt_validated"
    case receiptValidationFailed = "receipt_validation_failed"

    // User actions
    case paywallShown            = "paywall_shown"
    case paywallDismissed        = "paywall_dismissed"
    case paywallProductSelected  = "paywall_product_selected"
    case restorePurchaseTapped   = "restore_purchase_tapped"
}

// MARK: - Analytics Event

public struct AnalyticsEvent: Codable, Sendable, Identifiable {
    public let id: String
    public let type: AnalyticsEventType
    public let timestamp: Date
    public let sessionID: String
    public let userID: String?
    public let deviceID: String
    public let appVersion: String
    public let osVersion: String
    public let platform: String
    public let environment: String
    public let properties: EventProperties

    public init(
        type: AnalyticsEventType,
        sessionID: String,
        userID: String?,
        deviceID: String,
        appVersion: String,
        osVersion: String,
        environment: String,
        properties: EventProperties
    ) {
        self.id = UUID().uuidString
        self.type = type
        self.timestamp = Date()
        self.sessionID = sessionID
        self.userID = userID
        self.deviceID = deviceID
        self.appVersion = appVersion
        self.osVersion = osVersion
        self.platform = "iOS"
        self.environment = environment
        self.properties = properties
    }
}

// MARK: - Event Properties

public struct EventProperties: Codable, Sendable {
    // Subscription identifiers
    public var productID: String?
    public var originalTransactionID: String?
    public var transactionID: String?

    // Subscription details
    public var subscriptionPeriod: String?
    public var price: Decimal?
    public var currencyCode: String?
    public var localizedPrice: String?

    // Trial / offer
    public var isTrialPeriod: Bool?
    public var isIntroOfferPeriod: Bool?
    public var offerID: String?
    public var offerType: String?

    // Dates
    public var purchaseDate: Date?
    public var expirationDate: Date?
    public var cancellationDate: Date?

    // Revenue (computed)
    public var revenueUSD: Decimal?

    // Error info
    public var errorCode: String?
    public var errorDescription: String?

    // Paywall info
    public var paywallID: String?
    public var placementID: String?

    // Custom attributes (for extensibility)
    public var customAttributes: [String: String]?

    public init(
        productID: String? = nil,
        originalTransactionID: String? = nil,
        transactionID: String? = nil,
        subscriptionPeriod: String? = nil,
        price: Decimal? = nil,
        currencyCode: String? = nil,
        localizedPrice: String? = nil,
        isTrialPeriod: Bool? = nil,
        isIntroOfferPeriod: Bool? = nil,
        offerID: String? = nil,
        offerType: String? = nil,
        purchaseDate: Date? = nil,
        expirationDate: Date? = nil,
        cancellationDate: Date? = nil,
        revenueUSD: Decimal? = nil,
        errorCode: String? = nil,
        errorDescription: String? = nil,
        paywallID: String? = nil,
        placementID: String? = nil,
        customAttributes: [String: String]? = nil
    ) {
        self.productID = productID
        self.originalTransactionID = originalTransactionID
        self.transactionID = transactionID
        self.subscriptionPeriod = subscriptionPeriod
        self.price = price
        self.currencyCode = currencyCode
        self.localizedPrice = localizedPrice
        self.isTrialPeriod = isTrialPeriod
        self.isIntroOfferPeriod = isIntroOfferPeriod
        self.offerID = offerID
        self.offerType = offerType
        self.purchaseDate = purchaseDate
        self.expirationDate = expirationDate
        self.cancellationDate = cancellationDate
        self.revenueUSD = revenueUSD
        self.errorCode = errorCode
        self.errorDescription = errorDescription
        self.paywallID = paywallID
        self.placementID = placementID
        self.customAttributes = customAttributes
    }
}

// MARK: - Server Event Payload

public struct ServerEventPayload: Codable, Sendable {
    public let event: AnalyticsEvent
    public let receiptData: String?   // base64 encoded App Store receipt
    public let jws: String?           // JWS signed transaction (StoreKit 2)
    public let appBundleID: String

    public init(event: AnalyticsEvent, receiptData: String? = nil, jws: String? = nil, appBundleID: String) {
        self.event = event
        self.receiptData = receiptData
        self.jws = jws
        self.appBundleID = appBundleID
    }
}

// MARK: - Batch Payload

public struct BatchEventPayload: Codable, Sendable {
    public let events: [ServerEventPayload]
    public let batchID: String
    public let sentAt: Date

    public init(events: [ServerEventPayload]) {
        self.events = events
        self.batchID = UUID().uuidString
        self.sentAt = Date()
    }
}
