import Foundation
import StoreKit

// MARK: - Subscription Product

public struct SubscriptionProduct: Identifiable, Sendable, Hashable {
    public let id: String
    public let displayName: String
    public let description: String
    public let price: Decimal
    public let displayPrice: String
    public let currencyCode: String
    public let period: SubscriptionPeriod?
    public let introductoryOffer: IntroductoryOffer?
    public let promotionalOffers: [PromotionalOffer]
    public let isFamilyShareable: Bool

    // MARK: - Subscription Period

    public enum SubscriptionPeriod: String, Codable, Sendable, Hashable {
        case daily
        case weekly
        case monthly
        case twoMonths
        case threeMonths
        case sixMonths
        case annual

        public var displayName: String {
            switch self {
            case .daily:       return "Day"
            case .weekly:      return "Week"
            case .monthly:     return "Month"
            case .twoMonths:   return "2 Months"
            case .threeMonths: return "3 Months"
            case .sixMonths:   return "6 Months"
            case .annual:      return "Year"
            }
        }

        public var daysCount: Int {
            switch self {
            case .daily:       return 1
            case .weekly:      return 7
            case .monthly:     return 30
            case .twoMonths:   return 60
            case .threeMonths: return 90
            case .sixMonths:   return 180
            case .annual:      return 365
            }
        }

        @available(iOS 15.0, *)
        init?(skPeriod: Product.SubscriptionPeriod) {
            switch (skPeriod.unit, skPeriod.value) {
            case (.day, 1):    self = .daily
            case (.week, 1):   self = .weekly
            case (.month, 1):  self = .monthly
            case (.month, 2):  self = .twoMonths
            case (.month, 3):  self = .threeMonths
            case (.month, 6):  self = .sixMonths
            case (.year, 1):   self = .annual
            default:           return nil
            }
        }
    }

    // MARK: - Introductory Offer

    public struct IntroductoryOffer: Sendable, Hashable {
        public let price: Decimal
        public let displayPrice: String
        public let period: SubscriptionPeriod?
        public let periodCount: Int
        public let type: OfferType

        public enum OfferType: String, Sendable, Hashable {
            case freeTrial
            case payUpFront
            case payAsYouGo
        }
    }

    // MARK: - Promotional Offer

    public struct PromotionalOffer: Sendable, Hashable {
        public let id: String
        public let displayName: String
        public let price: Decimal
        public let displayPrice: String
        public let period: SubscriptionPeriod?
        public let type: IntroductoryOffer.OfferType
    }
}

// MARK: - StoreKit Conversion

@available(iOS 15.0, *)
extension SubscriptionProduct {
    init(from product: Product) {
        self.id = product.id
        self.displayName = product.displayName
        self.description = product.description
        self.price = product.price
        self.displayPrice = product.displayPrice
        self.currencyCode = product.priceFormatStyle.currencyCode
        self.isFamilyShareable = product.isFamilyShareable

        if let subscription = product.subscription {
            self.period = SubscriptionPeriod(skPeriod: subscription.subscriptionPeriod)

            if let intro = subscription.introductoryOffer {
                self.introductoryOffer = IntroductoryOffer(
                    price: intro.price,
                    displayPrice: intro.displayPrice,
                    period: SubscriptionPeriod(skPeriod: intro.period),
                    periodCount: intro.periodCount,
                    type: IntroductoryOffer.OfferType(from: intro.paymentMode)
                )
            } else {
                self.introductoryOffer = nil
            }

            self.promotionalOffers = subscription.promotionalOffers.map { promo in
                PromotionalOffer(
                    id: promo.id,
                    displayName: promo.displayName,
                    price: promo.price,
                    displayPrice: promo.displayPrice,
                    period: SubscriptionPeriod(skPeriod: promo.period),
                    type: IntroductoryOffer.OfferType(from: promo.paymentMode)
                )
            }
        } else {
            self.period = nil
            self.introductoryOffer = nil
            self.promotionalOffers = []
        }
    }
}

@available(iOS 15.0, *)
private extension SubscriptionProduct.IntroductoryOffer.OfferType {
    init(from mode: Product.SubscriptionOffer.PaymentMode) {
        switch mode {
        case .freeTrial:   self = .freeTrial
        case .payUpFront:  self = .payUpFront
        case .payAsYouGo:  self = .payAsYouGo
        default:           self = .freeTrial
        }
    }
}
