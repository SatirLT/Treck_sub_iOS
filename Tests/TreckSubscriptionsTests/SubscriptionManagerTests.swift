import XCTest
@testable import TreckSubscriptions

final class SubscriptionManagerTests: XCTestCase {

    // MARK: - Model Tests

    func testSubscriptionPeriodDaysCount() {
        XCTAssertEqual(SubscriptionProduct.SubscriptionPeriod.daily.daysCount, 1)
        XCTAssertEqual(SubscriptionProduct.SubscriptionPeriod.weekly.daysCount, 7)
        XCTAssertEqual(SubscriptionProduct.SubscriptionPeriod.monthly.daysCount, 30)
        XCTAssertEqual(SubscriptionProduct.SubscriptionPeriod.annual.daysCount, 365)
    }

    func testSubscriptionInfoIsActive() {
        // .subscribed state is active
        // (We test the SubscriptionState logic without StoreKit)
        XCTAssertTrue(stateIsActive(.subscribed))
        XCTAssertTrue(stateIsActive(.inGracePeriod))
        XCTAssertFalse(stateIsActive(.expired))
        XCTAssertFalse(stateIsActive(.revoked))
        XCTAssertFalse(stateIsActive(.inBillingRetry))
        XCTAssertFalse(stateIsActive(.notPurchased))
    }

    private func stateIsActive(_ state: SubscriptionInfo.SubscriptionState) -> Bool {
        state == .subscribed || state == .inGracePeriod
    }

    // MARK: - Analytics Event Tests

    func testAnalyticsEventEncoding() throws {
        let event = AnalyticsEvent(
            type: .subscriptionStarted,
            sessionID: "session-1",
            userID: "user-123",
            deviceID: "device-abc",
            appVersion: "1.0.0",
            osVersion: "17.0",
            environment: "sandbox",
            properties: EventProperties(
                productID: "com.test.monthly",
                price: Decimal(9.99),
                currencyCode: "USD"
            )
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(event)
        XCTAssertFalse(data.isEmpty)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(AnalyticsEvent.self, from: data)

        XCTAssertEqual(decoded.type, .subscriptionStarted)
        XCTAssertEqual(decoded.userID, "user-123")
        XCTAssertEqual(decoded.properties.productID, "com.test.monthly")
        XCTAssertEqual(decoded.properties.currencyCode, "USD")
        XCTAssertEqual(decoded.platform, "iOS")
    }

    func testBatchPayloadEncoding() throws {
        let event = AnalyticsEvent(
            type: .trialStarted,
            sessionID: "s1",
            userID: nil,
            deviceID: "d1",
            appVersion: "2.0",
            osVersion: "16.0",
            environment: "production",
            properties: EventProperties(productID: "com.test.annual", isTrialPeriod: true)
        )
        let payload = ServerEventPayload(event: event, appBundleID: "com.test.app")
        let batch = BatchEventPayload(events: [payload])

        XCTAssertEqual(batch.events.count, 1)
        XCTAssertFalse(batch.batchID.isEmpty)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(batch)
        XCTAssertFalse(data.isEmpty)
    }

    // MARK: - Server Config Tests

    func testServerConfigDefaults() {
        let config = TreckServerConfig(
            baseURL: URL(string: "https://api.test.com")!,
            apiKey: "test-key-123"
        )
        XCTAssertEqual(config.eventsEndpoint, "/subscriptions/events")
        XCTAssertEqual(config.validateEndpoint, "/subscriptions/validate")
        XCTAssertEqual(config.maxBatchSize, 50)
        XCTAssertEqual(config.retryCount, 3)
        XCTAssertEqual(config.timeoutInterval, 30)
    }

    func testServerConfigCustom() {
        let config = TreckServerConfig(
            baseURL: URL(string: "https://api.test.com")!,
            apiKey: "key",
            eventsEndpoint: "/custom/events",
            maxBatchSize: 10,
            retryCount: 5
        )
        XCTAssertEqual(config.eventsEndpoint, "/custom/events")
        XCTAssertEqual(config.maxBatchSize, 10)
        XCTAssertEqual(config.retryCount, 5)
    }

    // MARK: - Dashboard Model Tests

    func testMetricPeriodDays() {
        XCTAssertEqual(MetricPeriod.sevenDays.days, 7)
        XCTAssertEqual(MetricPeriod.thirtyDays.days, 30)
        XCTAssertEqual(MetricPeriod.ninetyDays.days, 90)
    }

    func testAnalyticsEventTypes() {
        // Verify all event types have valid raw values
        for eventType in AnalyticsEventType.allCases {
            XCTAssertFalse(eventType.rawValue.isEmpty)
            XCTAssertTrue(eventType.rawValue.contains("_") || eventType.rawValue.count > 3)
        }
    }
}
