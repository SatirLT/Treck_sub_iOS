import Foundation
import StoreKit

// MARK: - Subscription Info

public struct SubscriptionInfo: Sendable, Identifiable {
    public let id: String          // productID
    public let originalTransactionID: UInt64
    public let transactionID: UInt64
    public let state: SubscriptionState
    public let purchaseDate: Date
    public let expirationDate: Date?
    public let isInIntroOfferPeriod: Bool
    public let isInTrialPeriod: Bool
    public let autoRenewEnabled: Bool
    public let revocationDate: Date?
    public let revocationReason: RevocationReason?
    public let ownershipType: OwnershipType
    public let environment: Environment

    // MARK: - State

    public enum SubscriptionState: String, Codable, Sendable, Equatable {
        case subscribed         // Active subscription
        case expired            // Expired subscription
        case inGracePeriod      // Billing issue, grace period active
        case inBillingRetry     // Billing retry, past grace period
        case revoked            // Refunded or revoked by Apple
        case notPurchased       // Never purchased
    }

    // MARK: - Revocation Reason

    public enum RevocationReason: Int, Codable, Sendable {
        case other = 0
        case developerIssue = 1
    }

    // MARK: - Ownership

    public enum OwnershipType: String, Codable, Sendable {
        case purchased
        case familyShared
    }

    // MARK: - Environment

    public enum Environment: String, Codable, Sendable {
        case production = "Production"
        case sandbox = "Sandbox"
        case xcode = "Xcode"
    }

    // MARK: - Computed

    public var isActive: Bool {
        state == .subscribed || state == .inGracePeriod
    }

    public var daysUntilExpiration: Int? {
        guard let expirationDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: expirationDate).day
        return max(0, days ?? 0)
    }
}

// MARK: - StoreKit Conversion

@available(iOS 15.0, *)
extension SubscriptionInfo {

    /// Build SubscriptionInfo from a verified StoreKit transaction + subscription renewal info
    init?(
        transaction: Transaction,
        renewalInfo: Product.SubscriptionInfo.RenewalInfo?
    ) {
        guard case .verified(let tx) = Transaction.currentEntitlements.makeAsyncIterator() as? VerificationResult<Transaction> ?? .verified(transaction) else {
            return nil
        }
        _ = tx // silence unused warning

        self.id = transaction.productID
        self.originalTransactionID = transaction.originalID
        self.transactionID = transaction.id
        self.purchaseDate = transaction.purchaseDate
        self.expirationDate = transaction.expirationDate
        self.isInIntroOfferPeriod = transaction.isUpgraded == false && transaction.offerID != nil
        self.isInTrialPeriod = transaction.offer?.type == .introductory
        self.ownershipType = transaction.ownershipType == .familyShared ? .familyShared : .purchased
        self.revocationDate = transaction.revocationDate
        self.revocationReason = transaction.revocationReason.map {
            $0 == .developerIssue ? .developerIssue : .other
        }

        // Environment
        switch transaction.environment {
        case .production: self.environment = .production
        case .sandbox:    self.environment = .sandbox
        case .xcode:      self.environment = .xcode
        default:          self.environment = .sandbox
        }

        // State from renewal info
        if let renewal = renewalInfo {
            switch renewal.renewalDate {
            case .some where transaction.revocationDate != nil:
                self.state = .revoked
            default:
                break
            }
            self.autoRenewEnabled = renewal.willAutoRenew
        } else {
            self.autoRenewEnabled = false
        }

        if transaction.revocationDate != nil {
            self.state = .revoked
        } else if let expiry = transaction.expirationDate, expiry < Date() {
            self.state = .expired
        } else {
            self.state = .subscribed
        }
    }

    /// Simplified init from verified transaction
    init(verifiedTransaction transaction: Transaction, autoRenew: Bool, subscriptionState: SubscriptionState) {
        self.id = transaction.productID
        self.originalTransactionID = transaction.originalID
        self.transactionID = transaction.id
        self.purchaseDate = transaction.purchaseDate
        self.expirationDate = transaction.expirationDate
        self.isInIntroOfferPeriod = transaction.offer?.type == .introductory
        self.isInTrialPeriod = transaction.offer?.type == .introductory
        self.autoRenewEnabled = autoRenew
        self.ownershipType = transaction.ownershipType == .familyShared ? .familyShared : .purchased
        self.revocationDate = transaction.revocationDate
        self.revocationReason = transaction.revocationReason.map {
            $0 == .developerIssue ? .developerIssue : .other
        }
        self.state = subscriptionState

        switch transaction.environment {
        case .production: self.environment = .production
        case .sandbox:    self.environment = .sandbox
        case .xcode:      self.environment = .xcode
        default:          self.environment = .sandbox
        }
    }
}
