import Foundation

// MARK: - Event Queue
// Persistent queue that buffers events when offline and flushes when network is available.

actor EventQueue {

    // MARK: - State

    private var pendingPayloads: [ServerEventPayload] = []
    private let maxQueueSize: Int
    private let persistenceKey = "TreckSubscriptions.EventQueue"
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    // MARK: - Init

    init(maxQueueSize: Int = 500) {
        self.maxQueueSize = maxQueueSize
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        loadFromDisk()
    }

    // MARK: - Enqueue

    func enqueue(_ payload: ServerEventPayload) {
        if pendingPayloads.count >= maxQueueSize {
            // Drop oldest event to make room (sliding window)
            pendingPayloads.removeFirst()
        }
        pendingPayloads.append(payload)
        saveToDisk()
    }

    func enqueueAll(_ payloads: [ServerEventPayload]) {
        for payload in payloads {
            enqueue(payload)
        }
    }

    // MARK: - Dequeue (for sending)

    func dequeue(upTo count: Int) -> [ServerEventPayload] {
        let batch = Array(pendingPayloads.prefix(count))
        return batch
    }

    func confirmSent(count: Int) {
        let removeCount = min(count, pendingPayloads.count)
        pendingPayloads.removeFirst(removeCount)
        saveToDisk()
    }

    func requeue(_ payloads: [ServerEventPayload]) {
        // Prepend back to front (these failed and need retry)
        pendingPayloads.insert(contentsOf: payloads, at: 0)
        // Trim to max
        if pendingPayloads.count > maxQueueSize {
            pendingPayloads = Array(pendingPayloads.prefix(maxQueueSize))
        }
        saveToDisk()
    }

    var count: Int { pendingPayloads.count }
    var isEmpty: Bool { pendingPayloads.isEmpty }

    // MARK: - Persistence (UserDefaults for simplicity; use SQLite for production)

    private func saveToDisk() {
        guard let data = try? encoder.encode(pendingPayloads) else { return }
        UserDefaults.standard.set(data, forKey: persistenceKey)
    }

    private func loadFromDisk() {
        guard let data = UserDefaults.standard.data(forKey: persistenceKey),
              let payloads = try? decoder.decode([ServerEventPayload].self, from: data) else {
            return
        }
        pendingPayloads = payloads
    }

    func clear() {
        pendingPayloads.removeAll()
        UserDefaults.standard.removeObject(forKey: persistenceKey)
    }
}
