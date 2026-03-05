import Foundation

// MARK: - Server Configuration

public struct TreckServerConfig: Sendable {
    /// Base URL of your backend (e.g. "https://api.yourserver.com")
    public let baseURL: URL

    /// Secret API key sent in X-Api-Key header
    public let apiKey: String

    /// Endpoint path for subscription events (default: "/subscriptions/events")
    public let eventsEndpoint: String

    /// Endpoint path for receipt validation (default: "/subscriptions/validate")
    public let validateEndpoint: String

    /// Maximum events per batch request (default: 50)
    public let maxBatchSize: Int

    /// Retry count on network failure (default: 3)
    public let retryCount: Int

    /// Request timeout in seconds (default: 30)
    public let timeoutInterval: TimeInterval

    public init(
        baseURL: URL,
        apiKey: String,
        eventsEndpoint: String = "/subscriptions/events",
        validateEndpoint: String = "/subscriptions/validate",
        maxBatchSize: Int = 50,
        retryCount: Int = 3,
        timeoutInterval: TimeInterval = 30
    ) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.eventsEndpoint = eventsEndpoint
        self.validateEndpoint = validateEndpoint
        self.maxBatchSize = maxBatchSize
        self.retryCount = retryCount
        self.timeoutInterval = timeoutInterval
    }
}

// MARK: - Server Responses

public struct ServerResponse: Codable, Sendable {
    public let success: Bool
    public let message: String?
    public let data: AnyCodable?
}

public struct ValidationResponse: Codable, Sendable {
    public let isValid: Bool
    public let productID: String?
    public let expiresDate: Date?
    public let isTrialPeriod: Bool?
    public let originalTransactionID: String?
    public let environment: String?
    public let message: String?
}

// MARK: - Server Error

public enum ServerError: LocalizedError, Sendable {
    case invalidURL
    case noData
    case decodingFailed(String)
    case serverError(statusCode: Int, message: String?)
    case networkError(String)
    case unauthorized
    case rateLimited(retryAfter: TimeInterval?)
    case timeout

    public var errorDescription: String? {
        switch self {
        case .invalidURL:              return "Invalid server URL"
        case .noData:                  return "No data received from server"
        case .decodingFailed(let m):   return "Decoding failed: \(m)"
        case .serverError(let c, let m): return "Server error \(c): \(m ?? "Unknown")"
        case .networkError(let m):     return "Network error: \(m)"
        case .unauthorized:            return "Unauthorized. Check your API key."
        case .rateLimited(let t):      return "Rate limited. Retry after \(t.map { "\($0)s" } ?? "unknown time")"
        case .timeout:                 return "Request timed out"
        }
    }
}

// MARK: - AnyCodable (lightweight helper)

public struct AnyCodable: Codable, Sendable {
    public let value: Any

    public init(_ value: Any) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intVal = try? container.decode(Int.self) {
            value = intVal
        } else if let doubleVal = try? container.decode(Double.self) {
            value = doubleVal
        } else if let boolVal = try? container.decode(Bool.self) {
            value = boolVal
        } else if let stringVal = try? container.decode(String.self) {
            value = stringVal
        } else if let arrayVal = try? container.decode([AnyCodable].self) {
            value = arrayVal.map(\.value)
        } else if let dictVal = try? container.decode([String: AnyCodable].self) {
            value = dictVal.mapValues(\.value)
        } else {
            value = NSNull()
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case let intVal as Int:            try container.encode(intVal)
        case let doubleVal as Double:      try container.encode(doubleVal)
        case let boolVal as Bool:          try container.encode(boolVal)
        case let stringVal as String:      try container.encode(stringVal)
        case let arrayVal as [Any]:        try container.encode(arrayVal.map { AnyCodable($0) })
        case let dictVal as [String: Any]: try container.encode(dictVal.mapValues { AnyCodable($0) })
        default:                           try container.encodeNil()
        }
    }
}
