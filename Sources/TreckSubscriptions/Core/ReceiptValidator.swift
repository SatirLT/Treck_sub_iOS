import Foundation
import StoreKit

// MARK: - Receipt Validator

/// Handles App Store receipt retrieval and server-side validation.
/// StoreKit 2 uses JWS signed transactions (no receipt needed), but StoreKit 1 / legacy flows still use receipts.
public actor ReceiptValidator {

    private let serverConfig: TreckServerConfig
    private let apiClient: APIClient

    public init(serverConfig: TreckServerConfig, apiClient: APIClient) {
        self.serverConfig = serverConfig
        self.apiClient = apiClient
    }

    // MARK: - StoreKit 2: Validate JWS on your server

    /// Send the JWS-signed transaction to your server for validation.
    /// Your server calls Apple's /verifyReceipt or App Store Server API.
    public func validateJWS(_ jws: String, productID: String) async throws -> ValidationResponse {
        let body: [String: Any] = [
            "jws": jws,
            "productID": productID,
            "platform": "iOS"
        ]
        return try await apiClient.post(
            endpoint: serverConfig.validateEndpoint,
            body: body,
            responseType: ValidationResponse.self
        )
    }

    // MARK: - StoreKit 1: Get receipt data (legacy)

    /// Returns base64-encoded App Store receipt data (for legacy SKPaymentQueue flow).
    public func getReceiptData() -> String? {
        guard let url = Bundle.main.appStoreReceiptURL,
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return data.base64EncodedString()
    }

    /// Send legacy receipt to your server for validation.
    public func validateReceipt(productID: String) async throws -> ValidationResponse {
        guard let receiptData = getReceiptData() else {
            throw ReceiptValidatorError.receiptNotFound
        }

        let body: [String: Any] = [
            "receiptData": receiptData,
            "productID": productID,
            "platform": "iOS"
        ]
        return try await apiClient.post(
            endpoint: serverConfig.validateEndpoint,
            body: body,
            responseType: ValidationResponse.self
        )
    }

    // MARK: - StoreKit 2: Verify locally (no server needed)

    /// Locally check if the current user has active entitlements for a product.
    @available(iOS 15.0, *)
    public func hasActiveEntitlement(for productID: String) async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               tx.productID == productID,
               tx.revocationDate == nil {
                if let expiry = tx.expirationDate {
                    return expiry > Date()
                }
                return true
            }
        }
        return false
    }

    /// Get all active entitlements (StoreKit 2).
    @available(iOS 15.0, *)
    public func allActiveEntitlements() async -> [String] {
        var productIDs: [String] = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result, tx.revocationDate == nil {
                if let expiry = tx.expirationDate {
                    if expiry > Date() { productIDs.append(tx.productID) }
                } else {
                    productIDs.append(tx.productID)
                }
            }
        }
        return productIDs
    }
}

// MARK: - Errors

public enum ReceiptValidatorError: LocalizedError, Sendable {
    case receiptNotFound
    case invalidReceipt
    case serverValidationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .receiptNotFound:                return "App Store receipt not found on device"
        case .invalidReceipt:                 return "Receipt is invalid or expired"
        case .serverValidationFailed(let m):  return "Server validation failed: \(m)"
        }
    }
}
