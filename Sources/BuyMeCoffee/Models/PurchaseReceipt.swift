import Foundation

/// The verified outcome of a successful tip purchase.
public struct PurchaseReceipt: Sendable, Equatable {
    /// The purchased product's identifier.
    public let productID: String
    /// The verified StoreKit transaction identifier. Empty if the provider cannot report one.
    public let transactionID: String
    /// The product price (from the StoreKit `Product`).
    public let price: Decimal
    /// The ISO currency code of `price`. Empty if the provider cannot report one.
    public let currencyCode: String

    public init(productID: String, transactionID: String, price: Decimal, currencyCode: String) {
        self.productID = productID
        self.transactionID = transactionID
        self.price = price
        self.currencyCode = currencyCode
    }
}
