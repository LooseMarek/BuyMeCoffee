import SwiftUI

/// Drives the product-fetch and purchase flow for a tip list.
///
/// This is the shared, presentation-agnostic engine behind the tip jar: it fetches products
/// via the injected `ProductProvider` and drives a `loading → loaded / empty / error / thankYou`
/// state machine. `BuyMeCoffeeView` uses it today; other presentation modes (e.g. an inline
/// view) can reuse it without duplicating StoreKit/purchase logic.
///
/// Deliberately module-internal: it is a shared building block for views within this package,
/// not part of the public API surface host apps consume.
@MainActor
final class TipListViewModel: ObservableObject {
    enum State: Equatable {
        case loading
        case loaded([TipProduct])
        case empty
        case error(String)
        case thankYou

        static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.loading, .loading), (.empty, .empty), (.thankYou, .thankYou):
                return true
            case (.loaded(let l), .loaded(let r)):
                return l == r
            case (.error(let l), .error(let r)):
                return l == r
            default:
                return false
            }
        }
    }

    @Published var state: State = .loading

    /// Host analytics sink. Every event goes through `emit`, so each occurrence fires once.
    var onEvent: (@MainActor (BuyMeCoffeeEvent) -> Void)?

    /// `true` once a tier was tapped during this view model's lifetime.
    private(set) var hadSelection = false
    /// `true` once a purchase succeeded during this view model's lifetime.
    private(set) var purchased = false

    private var hasReportedViewed = false
    private var hasReportedDismissed = false
    private var isPurchasing = false
    private var reportedTransactionIDs: Set<String> = []

    private let provider: ProductProvider
    private let productIDs: [String]
    private let sortOrder: TipSortOrder

    init(
        provider: ProductProvider,
        productIDs: [String],
        sortOrder: TipSortOrder = .ascending,
        onEvent: (@MainActor (BuyMeCoffeeEvent) -> Void)? = nil
    ) {
        self.provider = provider
        self.productIDs = productIDs
        self.sortOrder = sortOrder
        self.onEvent = onEvent
    }

    private func emit(_ event: BuyMeCoffeeEvent) {
        onEvent?(event)
    }

    /// Reports `.viewed` once, the first time the jar is visible.
    func reportViewed() {
        guard !hasReportedViewed else { return }
        hasReportedViewed = true
        emit(.viewed)
    }

    /// Reports `.dismissed` once, with the state the jar was in when it went away.
    func reportDismissed() {
        guard !hasReportedDismissed else { return }
        hasReportedDismissed = true
        emit(.dismissed(stateAtDismiss: stateName, hadSelection: hadSelection, purchased: purchased))
    }

    /// A stable, analytics-friendly name for the current state.
    var stateName: String {
        switch state {
        case .loading: return "loading"
        case .loaded: return "loaded"
        case .empty: return "empty"
        case .error: return "error"
        case .thankYou: return "thankYou"
        }
    }

    func fetchProducts() async {
        do {
            let products = try await provider.fetchProducts(productIDs: productIDs)
            if products.isEmpty {
                state = .empty
                emit(.stateChanged(state: .empty, productCount: 0))
            } else {
                state = .loaded(sorted(products))
                emit(.stateChanged(state: .loaded, productCount: products.count))
            }
        } catch {
            state = .error(error.localizedDescription)
            emit(.stateChanged(state: .error, productCount: 0))
        }
    }

    /// Observes purchases that complete outside a direct `purchase` call (Ask to Buy approvals,
    /// other devices) until the calling task is cancelled — i.e. while the view is visible.
    func observeTransactionUpdates() async {
        for await receipt in provider.transactionUpdates(productIDs: productIDs) {
            if reportSuccess(receipt) {
                state = .thankYou
            }
        }
    }

    /// Emits `.purchaseSucceeded` unless this transaction was already reported.
    @discardableResult
    private func reportSuccess(_ receipt: PurchaseReceipt) -> Bool {
        if !receipt.transactionID.isEmpty {
            guard reportedTransactionIDs.insert(receipt.transactionID).inserted else { return false }
        }
        purchased = true
        emit(.purchaseSucceeded(
            productID: receipt.productID,
            transactionID: receipt.transactionID,
            price: receipt.price,
            currencyCode: receipt.currencyCode
        ))
        return true
    }

    /// Sorts products by price for the configured order. `sorted(by:)` is a guaranteed-stable
    /// sort, so equal-price products keep the provider's original order.
    private func sorted(_ products: [TipProduct]) -> [TipProduct] {
        products.sorted { lhs, rhs in
            switch sortOrder {
            case .ascending:
                return lhs.price < rhs.price
            case .descending:
                return lhs.price > rhs.price
            }
        }
    }

    /// Returns to the loaded product list after a thank-you (embedded contexts have no sheet to
    /// dismiss). Re-fetches products, matching the drawer's "reopen triggers a fresh fetch" model.
    func reset() async {
        await fetchProducts()
    }

    func purchase(_ product: TipProduct) async {
        // Ignore a second tap while a purchase is in flight so events fire once per attempt.
        guard !isPurchasing else { return }
        isPurchasing = true
        defer { isPurchasing = false }

        hadSelection = true
        emit(.tierSelected(productID: product.id))

        do {
            let receipt = try await provider.purchaseWithReceipt(product)
            reportSuccess(PurchaseReceipt(
                productID: product.id,
                transactionID: receipt.transactionID,
                price: receipt.price,
                currencyCode: receipt.currencyCode
            ))
            state = .thankYou
        } catch let error as PurchaseError {
            switch error {
            case .cancelled:
                // The payment sheet was dismissed: stay on the loaded list, no error.
                emit(.purchaseCancelled(productID: product.id))
            case .failed(let underlyingError):
                state = .error("Purchase failed: \(underlyingError.localizedDescription)")
                emit(.purchaseFailed(productID: product.id))
            case .pending:
                state = .error("Purchase is pending approval.")
                emit(.purchasePending(productID: product.id))
            }
        } catch {
            state = .error("Purchase failed: \(error.localizedDescription)")
            emit(.purchaseFailed(productID: product.id))
        }
    }
}
