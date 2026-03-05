import Foundation

// MARK: - Dashboard Stats (from server)

public struct DashboardStats: Codable, Sendable {
    public let activeSubscribers: Int
    public let totalSubscribers: Int
    public let mrr: Decimal              // Monthly Recurring Revenue
    public let arr: Decimal              // Annual Recurring Revenue
    public let trialConversionRate: Double // 0.0 - 1.0
    public let churnRate: Double           // 0.0 - 1.0
    public let avgRevenuePerUser: Decimal
    public let newSubscribersToday: Int
    public let newSubscribersThisMonth: Int
    public let cancelledToday: Int
    public let revenueToday: Decimal
    public let revenueThisMonth: Decimal
    public let revenueByProduct: [ProductRevenue]
    public let dailyRevenue: [DailyMetric]       // Last 30 days
    public let dailySubscribers: [DailyMetric]   // Last 30 days
    public let updatedAt: Date

    public struct ProductRevenue: Codable, Sendable, Identifiable {
        public var id: String { productID }
        public let productID: String
        public let displayName: String
        public let activeSubscribers: Int
        public let revenue: Decimal
        public let trialConversionRate: Double
    }

    public struct DailyMetric: Codable, Sendable, Identifiable {
        public var id: String { date }
        public let date: String   // "2024-01-15"
        public let value: Double
    }
}

// MARK: - Server Event Summary

public struct ServerEventSummary: Codable, Sendable, Identifiable {
    public let id: String
    public let eventType: String
    public let productID: String?
    public let userID: String?
    public let price: Decimal?
    public let currencyCode: String?
    public let timestamp: Date
    public let environment: String
}

// MARK: - Local Dashboard Stats (computed from local events)

public struct LocalDashboardStats: Sendable {
    public let productID: String
    public let displayName: String
    public let subscriptionState: SubscriptionInfo.SubscriptionState
    public let purchaseDate: Date?
    public let expirationDate: Date?
    public let isTrialPeriod: Bool
    public let autoRenewEnabled: Bool
    public let localEvents: [AnalyticsEvent]

    public var daysUntilExpiration: Int? {
        guard let exp = expirationDate else { return nil }
        return max(0, Calendar.current.dateComponents([.day], from: Date(), to: exp).day ?? 0)
    }

    public var subscriptionDurationDays: Int? {
        guard let start = purchaseDate else { return nil }
        return Calendar.current.dateComponents([.day], from: start, to: Date()).day
    }

    // Event counts
    public var renewalCount: Int {
        localEvents.filter { $0.type == .subscriptionRenewed }.count
    }

    public var totalRevenue: Decimal {
        localEvents
            .filter { [.subscriptionStarted, .subscriptionRenewed, .trialStarted].contains($0.type) }
            .compactMap { $0.properties.price }
            .reduce(0, +)
    }
}
