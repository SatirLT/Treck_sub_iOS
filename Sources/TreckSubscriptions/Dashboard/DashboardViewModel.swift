import Foundation
import SwiftUI
import Combine

// MARK: - Dashboard ViewModel

@MainActor
public final class DashboardViewModel: ObservableObject {

    // MARK: - Published

    @Published public private(set) var serverStats: DashboardStats?
    @Published public private(set) var recentEvents: [ServerEventSummary] = []
    @Published public private(set) var localStats: LocalDashboardStats?
    @Published public private(set) var isLoadingServer: Bool = false
    @Published public private(set) var isLoadingLocal: Bool = false
    @Published public private(set) var serverError: String?
    @Published public private(set) var selectedTab: DashboardTab = .overview
    @Published public private(set) var selectedPeriod: MetricPeriod = .thirtyDays

    // MARK: - Dependencies

    private let apiClient: APIClient?
    private let storeKitManager: StoreKitManager?
    private let analyticsTracker: AnalyticsTracker?

    // MARK: - Init

    public init(
        apiClient: APIClient? = nil,
        storeKitManager: StoreKitManager? = nil,
        analyticsTracker: AnalyticsTracker? = nil
    ) {
        self.apiClient = apiClient
        self.storeKitManager = storeKitManager
        self.analyticsTracker = analyticsTracker
    }

    // MARK: - Load Data

    public func load() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadServerStats() }
            group.addTask { await self.loadLocalStats() }
        }
    }

    public func refresh() async {
        await load()
    }

    // MARK: - Server Stats

    private func loadServerStats() async {
        guard let apiClient else { return }
        isLoadingServer = true
        serverError = nil

        do {
            async let stats = apiClient.fetchDashboardStats()
            async let events = apiClient.fetchRecentEvents(limit: 50)
            self.serverStats = try await stats
            self.recentEvents = try await events
        } catch {
            serverError = error.localizedDescription
        }

        isLoadingServer = false
    }

    // MARK: - Local Stats

    private func loadLocalStats() async {
        guard let storeKitManager else { return }
        isLoadingLocal = true

        if let activeInfo = storeKitManager.activeSubscription {
            localStats = LocalDashboardStats(
                productID: activeInfo.id,
                displayName: storeKitManager.products.first(where: { $0.id == activeInfo.id })?.displayName ?? activeInfo.id,
                subscriptionState: activeInfo.state,
                purchaseDate: activeInfo.purchaseDate,
                expirationDate: activeInfo.expirationDate,
                isTrialPeriod: activeInfo.isInTrialPeriod,
                autoRenewEnabled: activeInfo.autoRenewEnabled,
                localEvents: []
            )
        } else {
            localStats = nil
        }

        isLoadingLocal = false
    }

    // MARK: - UI Helpers

    public func setTab(_ tab: DashboardTab) {
        selectedTab = tab
    }

    public func setPeriod(_ period: MetricPeriod) {
        selectedPeriod = period
    }

    public var mrrFormatted: String {
        guard let mrr = serverStats?.mrr else { return "—" }
        return formatCurrency(mrr)
    }

    public var arrFormatted: String {
        guard let arr = serverStats?.arr else { return "—" }
        return formatCurrency(arr)
    }

    public var churnFormatted: String {
        guard let churn = serverStats?.churnRate else { return "—" }
        return String(format: "%.1f%%", churn * 100)
    }

    public var conversionFormatted: String {
        guard let rate = serverStats?.trialConversionRate else { return "—" }
        return String(format: "%.1f%%", rate * 100)
    }

    public var filteredDailyRevenue: [DashboardStats.DailyMetric] {
        let data = serverStats?.dailyRevenue ?? []
        return Array(data.suffix(selectedPeriod.days))
    }

    public var filteredDailySubscribers: [DashboardStats.DailyMetric] {
        let data = serverStats?.dailySubscribers ?? []
        return Array(data.suffix(selectedPeriod.days))
    }

    private func formatCurrency(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.maximumFractionDigits = 0
        return formatter.string(from: value as NSDecimalNumber) ?? "$0"
    }
}

// MARK: - Supporting Types

public enum DashboardTab: String, CaseIterable {
    case overview   = "Overview"
    case revenue    = "Revenue"
    case subscribers = "Subscribers"
    case events     = "Events"
}

public enum MetricPeriod: Int, CaseIterable {
    case sevenDays  = 7
    case thirtyDays = 30
    case ninetyDays = 90

    var days: Int { rawValue }

    var label: String {
        switch self {
        case .sevenDays:  return "7D"
        case .thirtyDays: return "30D"
        case .ninetyDays: return "90D"
        }
    }
}
