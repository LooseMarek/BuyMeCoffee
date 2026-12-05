import Foundation

/// Errors that can occur during a purchase attempt.
public enum PurchaseError: Error, Sendable {
    /// The user cancelled the purchase flow.
    case cancelled

    /// The purchase failed with an underlying error.
    case failed(Error)

    /// The purchase is pending (e.g., Ask to Buy waiting for parental approval).
    case pending
}

/// A protocol defining the contract for fetching products and processing purchases.
///
/// This protocol decouples the UI layer from StoreKit, allowing both live (`StoreKitProductProvider`)
/// and mock implementations to be used interchangeably.
public protocol ProductProvider: Sendable {
    /// Fetches products for the given product IDs.
    ///
    /// - Parameter productIDs: The exact product IDs to fetch (e.g., ["com.example.tip.small", "com.example.tip.large"]).
    /// - Returns: An array of `TipProduct` values for the requested IDs.
    /// - Throws: Any error that occurs during product fetching.
    func fetchProducts(productIDs: [String]) async throws -> [TipProduct]

    /// Attempts to purchase the specified product.
    ///
    /// - Parameter product: The product to purchase.
    /// - Throws: `PurchaseError` if the purchase is cancelled, fails, or is pending.
    func purchase(_ product: TipProduct) async throws

    /// Purchases the product and reports the verified receipt.
    ///
    /// The default implementation calls ``purchase(_:)`` and returns a receipt without a
    /// transaction ID or currency code, so existing providers keep working unchanged.
    /// `StoreKitProductProvider` overrides it with the verified `Transaction` and `Product` data.
    func purchaseWithReceipt(_ product: TipProduct) async throws -> PurchaseReceipt

    /// Verified, finished purchases for `productIDs` that arrive outside a direct `purchase` call
    /// (e.g. an Ask to Buy approval, or a purchase made on another device). The view observes
    /// this while it is visible so those results are never dropped. Defaults to an empty stream.
    func transactionUpdates(productIDs: [String]) -> AsyncStream<PurchaseReceipt>
}

extension ProductProvider {
    public func purchaseWithReceipt(_ product: TipProduct) async throws -> PurchaseReceipt {
        try await purchase(product)
        return PurchaseReceipt(productID: product.id, transactionID: "", price: product.price, currencyCode: "")
    }

    public func transactionUpdates(productIDs: [String]) -> AsyncStream<PurchaseReceipt> {
        AsyncStream { $0.finish() }
    }
}
