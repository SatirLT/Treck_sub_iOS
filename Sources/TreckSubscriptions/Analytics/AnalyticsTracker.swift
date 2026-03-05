import Foundation
import UIKit

// MARK: - Analytics Tracker

/// Central analytics component. Tracks subscription lifecycle events,
/// buffers them in a persistent queue, and flushes to your backend server.
public final class AnalyticsTracker: Sendable {

    // MARK: - Configuration

    public struct Config: Sendable {
        /// Flush interval in seconds (default: 15s)
        public let flushInterval: TimeInterval
        /// Events per batch (default: 20)
        public let batchSize: Int
        /// Whether to print events to console in debug (default: true in DEBUG)
        public let debugLogging: Bool

        public init(
            flushInterval: TimeInterval = 15,
            batchSize: Int = 20,
            debugLogging: Bool = {
                #if DEBUG
                return true
                #else
                return false
                #endif
            }()
        ) {
            self.flushInterval = flushInterval
            self.batchSize = batchSize
            self.debugLogging = debugLogging
        }
    }

    // MARK: - Properties

    private let config: Config
    private let serverConfig: TreckServerConfig
    private let apiClient: APIClient
    private let queue: EventQueue
    private let appBundleID: String
    private var flushTask: Task<Void, Never>?

    // Device / session context
    private let sessionID: String
    private let deviceID: String
    private let appVersion: String
    private let osVersion: String
    public var userID: String?

    // MARK: - Init

    public init(
        serverConfig: TreckServerConfig,
        apiClient: APIClient,
        userID: String? = nil,
        config: Config = Config()
    ) {
        self.serverConfig = serverConfig
        self.apiClient = apiClient
        self.config = config
        self.userID = userID
        self.queue = EventQueue(maxQueueSize: 500)
        self.appBundleID = Bundle.main.bundleIdentifier ?? "unknown"
        self.sessionID = UUID().uuidString
        self.deviceID = Self.getOrCreateDeviceID()
        self.appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        self.osVersion = UIDevice.current.systemVersion

        startAutoFlush()
        observeAppLifecycle()
    }

    deinit {
        flushTask?.cancel()
    }

    // MARK: - Track

    /// Track a subscription analytics event.
    public func track(
        type: AnalyticsEventType,
        properties: EventProperties,
        jws: String? = nil
    ) {
        let event = AnalyticsEvent(
            type: type,
            sessionID: sessionID,
            userID: userID,
            deviceID: deviceID,
            appVersion: appVersion,
            osVersion: osVersion,
            environment: isProduction ? "production" : "sandbox",
            properties: properties
        )

        let payload = ServerEventPayload(
            event: event,
            receiptData: nil, // populated by ReceiptValidator if needed
            jws: jws,
            appBundleID: appBundleID
        )

        if config.debugLogging {
            debugLog(event: event)
        }

        Task {
            await queue.enqueue(payload)
        }
    }

    // MARK: - Flush

    /// Immediately flush all queued events to the server.
    public func flush() async {
        let batchSize = min(config.batchSize, serverConfig.maxBatchSize)

        let batch = await queue.dequeue(upTo: batchSize)
        guard !batch.isEmpty else { return }

        let batchPayload = BatchEventPayload(events: batch)

        do {
            try await apiClient.postBatch(batchPayload, endpoint: serverConfig.eventsEndpoint)
            await queue.confirmSent(count: batch.count)

            if config.debugLogging {
                print("[TreckAnalytics] ✅ Flushed \(batch.count) events")
            }

            // Flush remaining if any
            let remaining = await queue.count
            if remaining > 0 {
                await flush()
            }
        } catch {
            // Requeue on failure — will retry on next flush
            await queue.requeue(batch)

            if config.debugLogging {
                print("[TreckAnalytics] ❌ Flush failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Queue Info

    public var pendingEventCount: Task<Int, Never> {
        Task { await queue.count }
    }

    // MARK: - Paywall Tracking Helpers

    public func trackPaywallShown(paywallID: String, placementID: String? = nil) {
        track(
            type: .paywallShown,
            properties: EventProperties(paywallID: paywallID, placementID: placementID)
        )
    }

    public func trackPaywallDismissed(paywallID: String) {
        track(
            type: .paywallDismissed,
            properties: EventProperties(paywallID: paywallID)
        )
    }

    public func trackProductSelected(productID: String, paywallID: String? = nil) {
        track(
            type: .paywallProductSelected,
            properties: EventProperties(productID: productID, paywallID: paywallID)
        )
    }

    // MARK: - Auto Flush

    private func startAutoFlush() {
        flushTask = Task(priority: .utility) { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(config.flushInterval * 1_000_000_000))
                await self.flush()
            }
        }
    }

    // MARK: - App Lifecycle

    private func observeAppLifecycle() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { await self?.flush() }
        }

        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { await self?.flush() }
        }
    }

    // MARK: - Debug Logging

    private func debugLog(event: AnalyticsEvent) {
        let props = event.properties
        var parts: [String] = ["[TreckAnalytics] 📊 \(event.type.rawValue)"]
        if let pid = props.productID  { parts.append("product=\(pid)") }
        if let p   = props.price      { parts.append("price=\(p)") }
        if let cur = props.currencyCode { parts.append(cur) }
        if let tid = props.transactionID { parts.append("txID=\(tid)") }
        print(parts.joined(separator: " | "))
    }

    // MARK: - Helpers

    private var isProduction: Bool {
        #if DEBUG
        return false
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent != "sandboxReceipt"
        #endif
    }

    private static func getOrCreateDeviceID() -> String {
        let key = "TreckSubscriptions.DeviceID"
        if let existing = UserDefaults.standard.string(forKey: key) {
            return existing
        }
        let newID = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        UserDefaults.standard.set(newID, forKey: key)
        return newID
    }
}
