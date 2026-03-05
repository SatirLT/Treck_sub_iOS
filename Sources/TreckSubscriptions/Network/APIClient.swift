import Foundation

// MARK: - API Client

/// HTTP client for sending subscription events and validation requests to your backend.
public actor APIClient {

    private let serverConfig: TreckServerConfig
    private let session: URLSession
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(serverConfig: TreckServerConfig) {
        self.serverConfig = serverConfig

        let sessionConfig = URLSessionConfiguration.default
        sessionConfig.timeoutIntervalForRequest = serverConfig.timeoutInterval
        sessionConfig.timeoutIntervalForResource = serverConfig.timeoutInterval * 3
        sessionConfig.httpAdditionalHeaders = [
            "Content-Type": "application/json",
            "Accept": "application/json",
            "X-Api-Key": serverConfig.apiKey,
            "X-Platform": "iOS",
            "X-SDK": "TreckSubscriptions/1.0.0"
        ]
        self.session = URLSession(configuration: sessionConfig)

        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.encoder.keyEncodingStrategy = .convertToSnakeCase

        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
        self.decoder.keyDecodingStrategy = .convertFromSnakeCase
    }

    // MARK: - Send Batch Events

    public func postBatch(_ batch: BatchEventPayload, endpoint: String) async throws {
        let url = try buildURL(endpoint: endpoint)
        let body = try encoder.encode(batch)
        let _ = try await performRequest(url: url, method: "POST", body: body, retryCount: serverConfig.retryCount)
    }

    // MARK: - POST with Decodable Response

    public func post<T: Decodable>(
        endpoint: String,
        body: [String: Any],
        responseType: T.Type
    ) async throws -> T {
        let url = try buildURL(endpoint: endpoint)
        let bodyData = try JSONSerialization.data(withJSONObject: body)
        let data = try await performRequest(url: url, method: "POST", body: bodyData, retryCount: serverConfig.retryCount)
        return try decoder.decode(responseType, from: data)
    }

    // MARK: - GET

    public func get<T: Decodable>(
        endpoint: String,
        queryParams: [String: String] = [:],
        responseType: T.Type
    ) async throws -> T {
        var url = try buildURL(endpoint: endpoint)
        if !queryParams.isEmpty {
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.queryItems = queryParams.map { URLQueryItem(name: $0.key, value: $0.value) }
            if let resolved = components?.url { url = resolved }
        }
        let data = try await performRequest(url: url, method: "GET", body: nil, retryCount: serverConfig.retryCount)
        return try decoder.decode(responseType, from: data)
    }

    // MARK: - Core Request

    private func performRequest(
        url: URL,
        method: String,
        body: Data?,
        retryCount: Int
    ) async throws -> Data {
        var lastError: Error = ServerError.networkError("Unknown")
        var delay: UInt64 = 2_000_000_000 // 2 seconds initial

        for attempt in 0...retryCount {
            if attempt > 0 {
                try await Task.sleep(nanoseconds: delay)
                delay = min(delay * 2, 32_000_000_000) // cap at 32s
            }

            do {
                var request = URLRequest(url: url)
                request.httpMethod = method
                request.httpBody = body

                let (data, response) = try await session.data(for: request)

                guard let httpResponse = response as? HTTPURLResponse else {
                    throw ServerError.networkError("Invalid response")
                }

                switch httpResponse.statusCode {
                case 200...299:
                    return data
                case 401:
                    throw ServerError.unauthorized  // Don't retry auth errors
                case 429:
                    let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After")
                        .flatMap { Double($0) }
                    throw ServerError.rateLimited(retryAfter: retryAfter)
                case 400...499:
                    let message = String(data: data, encoding: .utf8)
                    throw ServerError.serverError(statusCode: httpResponse.statusCode, message: message)
                case 500...599:
                    // Server error — retry
                    lastError = ServerError.serverError(statusCode: httpResponse.statusCode, message: nil)
                    continue
                default:
                    throw ServerError.serverError(statusCode: httpResponse.statusCode, message: nil)
                }
            } catch let error as ServerError {
                // Don't retry client errors
                switch error {
                case .unauthorized, .serverError(400...499, _):
                    throw error
                default:
                    lastError = error
                }
            } catch {
                lastError = ServerError.networkError(error.localizedDescription)
            }
        }

        throw lastError
    }

    // MARK: - URL Building

    private func buildURL(endpoint: String) throws -> URL {
        let urlString = serverConfig.baseURL.absoluteString.trimmingCharacters(in: .init(charactersIn: "/"))
                        + "/" + endpoint.trimmingCharacters(in: .init(charactersIn: "/"))
        guard let url = URL(string: urlString) else {
            throw ServerError.invalidURL
        }
        return url
    }
}

// MARK: - Dashboard API Extension

extension APIClient {

    /// Fetch subscription dashboard stats from your server
    public func fetchDashboardStats() async throws -> DashboardStats {
        return try await get(
            endpoint: "/subscriptions/dashboard/stats",
            responseType: DashboardStats.self
        )
    }

    /// Fetch recent subscription events from server for dashboard display
    public func fetchRecentEvents(limit: Int = 50) async throws -> [ServerEventSummary] {
        return try await get(
            endpoint: "/subscriptions/dashboard/events",
            queryParams: ["limit": "\(limit)"],
            responseType: [ServerEventSummary].self
        )
    }
}
