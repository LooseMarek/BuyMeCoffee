/// A low-emphasis text action shown below the tier rows in the drawer (e.g. "Maybe later").
///
/// Tapping it runs `action` and then dismisses the drawer. At most two are shown.
public struct BuyMeCoffeeFooterAction: Sendable {
    /// The text shown for the action.
    public let title: String
    /// Runs when the action is tapped, just before the drawer dismisses.
    public let action: @MainActor () -> Void

    public init(title: String, action: @escaping @MainActor () -> Void) {
        self.title = title
        self.action = action
    }
}
