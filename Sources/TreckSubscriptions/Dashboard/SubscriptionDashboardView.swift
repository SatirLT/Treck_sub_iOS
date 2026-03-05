import SwiftUI
import Charts

// MARK: - Main Dashboard View

@available(iOS 16.0, *)
public struct SubscriptionDashboardView: View {

    @StateObject private var vm: DashboardViewModel

    public init(
        apiClient: APIClient? = nil,
        storeKitManager: StoreKitManager? = nil,
        analyticsTracker: AnalyticsTracker? = nil
    ) {
        _vm = StateObject(wrappedValue: DashboardViewModel(
            apiClient: apiClient,
            storeKitManager: storeKitManager,
            analyticsTracker: analyticsTracker
        ))
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Tab selector
                tabSelector

                ScrollView {
                    switch vm.selectedTab {
                    case .overview:    overviewTab
                    case .revenue:     revenueTab
                    case .subscribers: subscribersTab
                    case .events:      eventsTab
                    }
                }
                .refreshable { await vm.refresh() }
            }
            .navigationTitle("Subscriptions")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    periodPicker
                }
            }
        }
        .task { await vm.load() }
    }

    // MARK: - Tab Selector

    private var tabSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(DashboardTab.allCases, id: \.self) { tab in
                    Button(tab.rawValue) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            vm.setTab(tab)
                        }
                    }
                    .buttonStyle(TabButtonStyle(isSelected: vm.selectedTab == tab))
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(Color(.systemGroupedBackground))
    }

    private var periodPicker: some View {
        Picker("Period", selection: Binding(
            get: { vm.selectedPeriod },
            set: { vm.setPeriod($0) }
        )) {
            ForEach(MetricPeriod.allCases, id: \.self) { period in
                Text(period.label).tag(period)
            }
        }
        .pickerStyle(.segmented)
        .frame(width: 140)
    }

    // MARK: - Overview Tab

    private var overviewTab: some View {
        LazyVStack(spacing: 16) {
            // Local subscription card
            if let local = vm.localStats {
                localSubscriptionCard(local)
            }

            // KPI Cards
            if let stats = vm.serverStats {
                kpiGrid(stats)
            } else if vm.isLoadingServer {
                loadingPlaceholder(rows: 2)
            } else if let err = vm.serverError {
                errorBanner(err)
            }

            // Revenue chart
            revenueChartSection
        }
        .padding()
    }

    // MARK: - Revenue Tab

    private var revenueTab: some View {
        LazyVStack(spacing: 16) {
            revenueChartSection
            if let stats = vm.serverStats {
                productRevenueList(stats.revenueByProduct)
            }
        }
        .padding()
    }

    // MARK: - Subscribers Tab

    private var subscribersTab: some View {
        LazyVStack(spacing: 16) {
            subscribersChartSection
            if let stats = vm.serverStats {
                subscriptionMetricsSection(stats)
            }
        }
        .padding()
    }

    // MARK: - Events Tab

    private var eventsTab: some View {
        LazyVStack(spacing: 8) {
            if vm.recentEvents.isEmpty && !vm.isLoadingServer {
                emptyState(message: "No events yet", systemImage: "tray")
            } else {
                ForEach(vm.recentEvents) { event in
                    EventRowView(event: event)
                }
            }
        }
        .padding()
    }

    // MARK: - Components

    private func localSubscriptionCard(_ stats: LocalDashboardStats) -> some View {
        DashCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("My Subscription", systemImage: "person.fill")
                        .font(.headline)
                    Spacer()
                    subscriptionStateBadge(stats.subscriptionState)
                }

                Divider()

                HStack {
                    metricItem(label: "Product", value: stats.displayName)
                    Spacer()
                    if stats.isTrialPeriod {
                        Label("Trial", systemImage: "gift.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                if let days = stats.daysUntilExpiration {
                    metricItem(
                        label: days > 0 ? "Renews in" : "Expired",
                        value: "\(days) days"
                    )
                }

                if let duration = stats.subscriptionDurationDays {
                    metricItem(label: "Member for", value: "\(duration) days")
                }

                HStack {
                    metricItem(
                        label: "Auto-renew",
                        value: stats.autoRenewEnabled ? "On" : "Off"
                    )
                    Spacer()
                    metricItem(label: "Renewals", value: "\(stats.renewalCount)")
                }
            }
        }
    }

    private func kpiGrid(_ stats: DashboardStats) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            KPICard(
                title: "Active",
                value: "\(stats.activeSubscribers)",
                subtitle: "+\(stats.newSubscribersToday) today",
                trend: .positive,
                icon: "person.2.fill",
                color: .blue
            )
            KPICard(
                title: "MRR",
                value: vm.mrrFormatted,
                subtitle: "ARR \(vm.arrFormatted)",
                trend: .neutral,
                icon: "dollarsign.circle.fill",
                color: .green
            )
            KPICard(
                title: "Churn",
                value: vm.churnFormatted,
                subtitle: "\(stats.cancelledToday) today",
                trend: stats.churnRate > 0.05 ? .negative : .positive,
                icon: "arrow.down.circle.fill",
                color: stats.churnRate > 0.05 ? .red : .green
            )
            KPICard(
                title: "Trial Conv.",
                value: vm.conversionFormatted,
                subtitle: "Trial to paid",
                trend: stats.trialConversionRate > 0.3 ? .positive : .negative,
                icon: "arrow.up.circle.fill",
                color: .purple
            )
        }
    }

    private var revenueChartSection: some View {
        DashCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Daily Revenue", systemImage: "chart.line.uptrend.xyaxis")
                    .font(.headline)

                let data = vm.filteredDailyRevenue
                if data.isEmpty {
                    emptyChart
                } else {
                    Chart(data) { point in
                        AreaMark(
                            x: .value("Date", point.date),
                            y: .value("Revenue", point.value)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.green.opacity(0.4), .green.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value("Revenue", point.value)
                        )
                        .foregroundStyle(.green)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                    }
                    .frame(height: 160)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: strideInterval(for: data.count))) { val in
                            AxisValueLabel(format: .verbatim(val.as(String.self) ?? ""))
                                .font(.caption2)
                        }
                    }
                    .chartYAxis {
                        AxisMarks { val in
                            AxisValueLabel {
                                if let v = val.as(Double.self) {
                                    Text("$\(Int(v))")
                                        .font(.caption2)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var subscribersChartSection: some View {
        DashCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Daily Subscribers", systemImage: "person.3.fill")
                    .font(.headline)

                let data = vm.filteredDailySubscribers
                if data.isEmpty {
                    emptyChart
                } else {
                    Chart(data) { point in
                        BarMark(
                            x: .value("Date", point.date),
                            y: .value("Subscribers", point.value)
                        )
                        .foregroundStyle(.blue.gradient)
                        .cornerRadius(3)
                    }
                    .frame(height: 160)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: strideInterval(for: data.count))) { _ in
                            AxisValueLabel()
                                .font(.caption2)
                        }
                    }
                }
            }
        }
    }

    private func productRevenueList(_ products: [DashboardStats.ProductRevenue]) -> some View {
        DashCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Revenue by Product", systemImage: "chart.bar.fill")
                    .font(.headline)

                ForEach(products) { product in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(product.displayName).font(.subheadline).fontWeight(.medium)
                            Text("\(product.activeSubscribers) active")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(formatCurrency(product.revenue))
                                .font(.subheadline).fontWeight(.semibold)
                            Text(String(format: "%.0f%% conv.", product.trialConversionRate * 100))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if product.id != products.last?.id {
                        Divider()
                    }
                }
            }
        }
    }

    private func subscriptionMetricsSection(_ stats: DashboardStats) -> some View {
        DashCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Subscriber Metrics", systemImage: "person.fill.checkmark")
                    .font(.headline)

                metricRow(label: "Total Subscribers", value: "\(stats.totalSubscribers)")
                Divider()
                metricRow(label: "Active Subscribers", value: "\(stats.activeSubscribers)")
                Divider()
                metricRow(label: "New This Month", value: "\(stats.newSubscribersThisMonth)")
                Divider()
                metricRow(label: "Cancelled Today", value: "\(stats.cancelledToday)")
                Divider()
                metricRow(label: "ARPU", value: formatCurrency(stats.avgRevenuePerUser))
            }
        }
    }

    // MARK: - Helpers

    private func subscriptionStateBadge(_ state: SubscriptionInfo.SubscriptionState) -> some View {
        let (color, text): (Color, String) = {
            switch state {
            case .subscribed:      return (.green, "Active")
            case .inGracePeriod:   return (.orange, "Grace Period")
            case .inBillingRetry:  return (.orange, "Billing Issue")
            case .expired:         return (.red, "Expired")
            case .revoked:         return (.red, "Revoked")
            case .notPurchased:    return (.gray, "Not Subscribed")
            }
        }()

        return Text(text)
            .font(.caption).fontWeight(.semibold)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    private func metricItem(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline).fontWeight(.semibold)
        }
    }

    private func metricRow(label: String, value: String) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.subheadline).fontWeight(.semibold)
        }
    }

    private var emptyChart: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color(.systemFill))
            .frame(height: 160)
            .overlay(Text("No data").foregroundStyle(.secondary))
    }

    private func emptyState(message: String, systemImage: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(message).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
            Text(message).font(.caption).foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.red.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func loadingPlaceholder(rows: Int) -> some View {
        VStack(spacing: 12) {
            ForEach(0..<rows, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemFill))
                    .frame(height: 80)
                    .shimmering()
            }
        }
    }

    private func strideInterval(for count: Int) -> Int {
        switch count {
        case 0..<10:   return 1
        case 10..<30:  return 5
        default:       return 10
        }
    }

    private func formatCurrency(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.maximumFractionDigits = 0
        return formatter.string(from: value as NSDecimalNumber) ?? "$0"
    }
}

// MARK: - KPI Card

@available(iOS 16.0, *)
struct KPICard: View {
    let title: String
    let value: String
    let subtitle: String
    let trend: Trend
    let icon: String
    let color: Color

    enum Trend { case positive, negative, neutral }

    var body: some View {
        DashCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(color)
                        .font(.title3)
                    Spacer()
                    trendIcon
                }
                Text(value)
                    .font(.title2).fontWeight(.bold)
                    .minimumScaleFactor(0.7)
                Text(title)
                    .font(.caption).fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var trendIcon: some View {
        switch trend {
        case .positive: return Image(systemName: "arrow.up.right").foregroundStyle(.green)
        case .negative: return Image(systemName: "arrow.down.right").foregroundStyle(.red)
        case .neutral:  return Image(systemName: "minus").foregroundStyle(.secondary)
        }
    }
}

// MARK: - Event Row

@available(iOS 16.0, *)
struct EventRowView: View {
    let event: ServerEventSummary

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(eventColor.opacity(0.15))
                .frame(width: 36, height: 36)
                .overlay(
                    Image(systemName: eventIcon)
                        .font(.caption)
                        .foregroundStyle(eventColor)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(event.eventType.replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(.subheadline).fontWeight(.medium)
                if let pid = event.productID {
                    Text(pid).font(.caption).foregroundStyle(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if let price = event.price {
                    Text(formatPrice(price, currency: event.currencyCode))
                        .font(.subheadline).fontWeight(.semibold)
                }
                Text(event.timestamp, format: .relative(presentation: .named))
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    private var eventColor: Color {
        switch event.eventType {
        case _ where event.eventType.contains("started"):  return .green
        case _ where event.eventType.contains("expired"):  return .red
        case _ where event.eventType.contains("revoked"):  return .red
        case _ where event.eventType.contains("cancelled"): return .orange
        case _ where event.eventType.contains("renewed"):  return .blue
        default: return .gray
        }
    }

    private var eventIcon: String {
        switch event.eventType {
        case _ where event.eventType.contains("trial"):     return "gift.fill"
        case _ where event.eventType.contains("started"):   return "checkmark.circle.fill"
        case _ where event.eventType.contains("expired"):   return "clock.badge.xmark.fill"
        case _ where event.eventType.contains("revoked"):   return "xmark.circle.fill"
        case _ where event.eventType.contains("cancelled"): return "minus.circle.fill"
        case _ where event.eventType.contains("renewed"):   return "arrow.clockwise.circle.fill"
        default: return "bell.fill"
        }
    }

    private func formatPrice(_ price: Decimal, currency: String?) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency ?? "USD"
        return formatter.string(from: price as NSDecimalNumber) ?? "\(price)"
    }
}

// MARK: - DashCard Container

@available(iOS 16.0, *)
struct DashCard<Content: View>: View {
    let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        content()
            .padding()
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Tab Button Style

@available(iOS 16.0, *)
struct TabButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline).fontWeight(isSelected ? .semibold : .regular)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(isSelected ? Color.accentColor : Color(.systemFill))
            .foregroundStyle(isSelected ? .white : .primary)
            .clipShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
    }
}

// MARK: - Shimmer Effect

@available(iOS 16.0, *)
extension View {
    func shimmering() -> some View {
        modifier(ShimmerModifier())
    }
}

@available(iOS 16.0, *)
struct ShimmerModifier: ViewModifier {
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay(
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: .clear, location: phase - 0.2),
                        .init(color: .white.opacity(0.4), location: phase),
                        .init(color: .clear, location: phase + 0.2)
                    ]),
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .animation(.linear(duration: 1.2).repeatForever(autoreverses: false), value: phase)
            )
            .onAppear { phase = 1.5 }
            .clipped()
    }
}
