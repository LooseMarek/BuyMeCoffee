import StoreKit

enum StoreKitProductProviderError: Error {
    case productNotFound
    case unverifiedTransaction
    case unknownPurchaseResult
}

/// A concrete `ProductProvider` that uses StoreKit 2 to fetch and purchase products.
///
/// Use `StoreKitProductProvider.live()` for production.
/// Inject `fetcher` and `purchaser` in tests to avoid live StoreKit calls.
public final class StoreKitProductProvider: ProductProvider, @unchecked Sendable {

    public typealias ProductTuple = (id: String, displayName: String, description: String, displayPrice: String, price: Decimal)
    public typealias Fetcher = @Sendable ([String]) async throws -> [ProductTuple]
    public typealias Purchaser = @Sendable (TipProduct) async throws -> Void
    public typealias ReceiptPurchaser = @Sendable (TipProduct) async throws -> PurchaseReceipt
    public typealias UpdatesObserver = @Sendable ([String]) -> AsyncStream<PurchaseReceipt>

    private let fetcher: Fetcher
    private let receiptPurchaser: ReceiptPurchaser
    private let updatesObserver: UpdatesObserver

    /// Creates a provider with injectable dependencies — intended for testing.
    public init(
        fetcher: @escaping Fetcher,
        purchaser: @escaping Purchaser = { _ in }
    ) {
        self.fetcher = fetcher
        self.receiptPurchaser = { product in
            try await purchaser(product)
            return PurchaseReceipt(productID: product.id, transactionID: "", price: product.price, currencyCode: "")
        }
        self.updatesObserver = { _ in AsyncStream { $0.finish() } }
    }

    /// Creates a provider whose purchaser reports a verified receipt — intended for testing and
    /// custom StoreKit wiring.
    public init(
        fetcher: @escaping Fetcher,
        receiptPurchaser: @escaping ReceiptPurchaser,
        updatesObserver: @escaping UpdatesObserver = { _ in AsyncStream { $0.finish() } }
    ) {
        self.fetcher = fetcher
        self.receiptPurchaser = receiptPurchaser
        self.updatesObserver = updatesObserver
    }

    /// Creates a production provider backed by the live StoreKit 2 APIs.
    ///
    /// Successful transactions are verified and finished. A user-cancelled payment sheet maps to
    /// `PurchaseError.cancelled`. `Transaction.updates` is observed (while the view is visible)
    /// for the configured product IDs; verified updates are finished and reported.
    public static func live() -> StoreKitProductProvider {
        StoreKitProductProvider(
            fetcher: { ids in
                try await Product.products(for: ids).map {
                    (id: $0.id, displayName: $0.displayName, description: $0.description, displayPrice: $0.displayPrice, price: $0.price)
                }
            },
            receiptPurchaser: { product in
                let products = try await Product.products(for: [product.id])
                guard let storeProduct = products.first else {
                    throw PurchaseError.failed(StoreKitProductProviderError.productNotFound)
                }
                let result: Product.PurchaseResult
                do {
                    result = try await storeProduct.purchase()
                } catch StoreKitError.userCancelled {
                    throw PurchaseError.cancelled
                }
                switch result {
                case .success(let verification):
                    switch verification {
                    case .verified(let transaction):
                        await transaction.finish()
                        return PurchaseReceipt(
                            productID: storeProduct.id,
                            transactionID: String(transaction.id),
                            price: storeProduct.price,
                            currencyCode: storeProduct.priceFormatStyle.currencyCode
                        )
                    case .unverified:
                        throw PurchaseError.failed(StoreKitProductProviderError.unverifiedTransaction)
                    }
                case .userCancelled:
                    throw PurchaseError.cancelled
                case .pending:
                    throw PurchaseError.pending
                @unknown default:
                    throw PurchaseError.failed(StoreKitProductProviderError.unknownPurchaseResult)
                }
            },
            updatesObserver: { productIDs in
                AsyncStream { continuation in
                    let task = Task {
                        for await result in Transaction.updates {
                            // Only touch tip transactions; never finish the host app's other purchases.
                            guard case .verified(let transaction) = result,
                                  productIDs.contains(transaction.productID) else { continue }
                            await transaction.finish()
                            guard transaction.revocationDate == nil else { continue }
                            let storeProduct = try? await Product.products(for: [transaction.productID]).first
                            continuation.yield(PurchaseReceipt(
                                productID: transaction.productID,
                                transactionID: String(transaction.id),
                                price: storeProduct?.price ?? 0,
                                currencyCode: storeProduct?.priceFormatStyle.currencyCode ?? ""
                            ))
                        }
                        continuation.finish()
                    }
                    continuation.onTermination = { _ in task.cancel() }
                }
            }
        )
    }

    public func fetchProducts(productIDs: [String]) async throws -> [TipProduct] {
        let tuples = try await fetcher(productIDs)
        return tuples.map { TipProduct(id: $0.id, displayName: $0.displayName, description: $0.description, displayPrice: $0.displayPrice, price: $0.price) }
    }

    public func purchase(_ product: TipProduct) async throws {
        _ = try await receiptPurchaser(product)
    }

    public func purchaseWithReceipt(_ product: TipProduct) async throws -> PurchaseReceipt {
        try await receiptPurchaser(product)
    }

    public func transactionUpdates(productIDs: [String]) -> AsyncStream<PurchaseReceipt> {
        updatesObserver(productIDs)
    }
}
