import Foundation

/// A funnel event emitted by the tip jar, intended for host-app analytics.
///
/// Pass an `onEvent` closure to `.buyMeCoffee(...)`, `BuyMeCoffeeView` or `BuyMeCoffeeInlineView`
/// to receive these. Each event fires exactly once per occurrence and is delivered on the main
/// actor. The package never logs or transmits anything itself.
public enum BuyMeCoffeeEvent: Sendable, Equatable {

    /// The product-fetch outcome reported by ``stateChanged(state:productCount:)``.
    public enum State: String, Sendable, Equatable {
        /// Products were fetched and the tiers are shown.
        case loaded
        /// The fetch succeeded but returned no products.
        case empty
        /// The fetch failed.
        case error
    }

    /// The jar became visible. Fires once per presentation of the drawer / per inline view lifetime.
    case viewed

    /// Products were fetched. `productCount` is `0` for `.empty` and `.error`.
    case stateChanged(state: State, productCount: Int)

    /// The user tapped a tier, before the Apple payment sheet is shown.
    case tierSelected(productID: String)

    /// A purchase completed and the verified transaction was finished.
    ///
    /// `transactionID` comes from the verified StoreKit `Transaction`; `price` and `currencyCode`
    /// come from the StoreKit `Product`. Providers that do not report a receipt yield an empty
    /// `transactionID` / `currencyCode`.
    case purchaseSucceeded(productID: String, transactionID: String, price: Decimal, currencyCode: String)

    /// The user closed the payment sheet without buying. The jar stays in its loaded state.
    case purchaseCancelled(productID: String)

    /// The purchase is awaiting approval (e.g. Ask to Buy).
    case purchasePending(productID: String)

    /// The purchase failed.
    case purchaseFailed(productID: String)

    /// The drawer went away (drawer only; never emitted by the inline view).
    ///
    /// - `stateAtDismiss`: one of `"loading"`, `"loaded"`, `"empty"`, `"error"`, `"thankYou"`.
    /// - `hadSelection`: `true` if a tier was tapped before dismissal.
    /// - `purchased`: `true` if a purchase succeeded during this presentation.
    case dismissed(stateAtDismiss: String, hadSelection: Bool, purchased: Bool)
}
