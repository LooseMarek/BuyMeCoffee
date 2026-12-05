import SwiftUI

/// A view modifier that presents the Buy Me a Coffee drawer as a sheet.
///
/// This is the primary integration point for host apps. Apply it to any view to enable
/// tip drawer presentation with a single line of code.
///
/// ## Usage
///
/// ```swift
/// @State private var showTipJar = false
///
/// var body: some View {
///     Button("Support") {
///         showTipJar = true
///     }
///     .buyMeCoffee(
///         isPresented: $showTipJar,
///         productIDs: [
///             "com.example.tip.small",
///             "com.example.tip.medium",
///             "com.example.tip.large"
///         ]
///     )
/// }
/// ```
///
/// ## Parameters
///
/// - `isPresented`: A binding that controls whether the drawer is presented
/// - `productIDs`: The exact App Store Connect product IDs to fetch
/// - `theme`: Optional theme. Defaults to `BuyMeCoffeeTheme.default`
struct BuyMeCoffeeViewModifier: ViewModifier {

    @Binding var isPresented: Bool
    let productIDs: [String]
    let theme: BuyMeCoffeeTheme
    let sortOrder: TipSortOrder
    let headerLabels: DrawerHeaderLabels
    let emptyStateLabels: EmptyStateLabels
    let errorStateLabels: ErrorStateLabels
    let thankYouLabels: ThankYouLabels
    var detents: Set<PresentationDetent> = [.medium]
    var title: String?
    var subtitle: String?
    var systemImageName: String?
    var footerActions: [BuyMeCoffeeFooterAction] = []
    var productProvider: ProductProvider = StoreKitProductProvider.live()
    var onEvent: (@MainActor (BuyMeCoffeeEvent) -> Void)?

    func body(content: Content) -> some View {
        content
            .environment(\.buyMeCoffeeIsPresented, $isPresented)
            .sheet(isPresented: $isPresented) {
                makeDrawerView()
                    .presentationDetents(detents.isEmpty ? [.medium] : detents)
                    .environment(\.buyMeCoffeeTheme, theme)
            }
    }

    /// Builds the drawer presented in the sheet. Kept separate so the `sortOrder` threading is
    /// unit-testable without driving sheet presentation.
    func makeDrawerView() -> BuyMeCoffeeView {
        BuyMeCoffeeView(
            provider: productProvider,
            productIDs: productIDs,
            sortOrder: sortOrder,
            headerLabels: headerLabels,
            emptyStateLabels: emptyStateLabels,
            errorStateLabels: errorStateLabels,
            thankYouLabels: thankYouLabels,
            title: title,
            subtitle: subtitle,
            systemImageName: systemImageName,
            footerActions: footerActions,
            onEvent: onEvent
        )
    }
}

extension View {
    /// Presents the Buy Me a Coffee tip drawer as a sheet.
    ///
    /// Apply this modifier to any view to enable tip drawer presentation. The drawer is
    /// presented as a sheet when `isPresented` becomes `true`.
    ///
    /// ## Example
    ///
    /// ```swift
    /// @State private var showTipJar = false
    ///
    /// var body: some View {
    ///     Button("Support") {
    ///         showTipJar = true
    ///     }
    ///     .buyMeCoffee(
    ///         isPresented: $showTipJar,
    ///         productIDs: [
    ///             "com.example.tip.small",
    ///             "com.example.tip.medium",
    ///             "com.example.tip.large"
    ///         ]
    ///     )
    /// }
    /// ```
    ///
    /// ## Parameters
    ///
    /// - Parameters:
    ///   - isPresented: A binding that controls whether the drawer is presented
    ///   - productIDs: The exact App Store Connect product IDs to fetch.
    ///     The drawer will fetch all products matching these IDs.
    ///   - theme: Optional theme. Defaults to `BuyMeCoffeeTheme.default`
    ///   - detents: Sheet detents (iOS). Defaults to `[.medium]`.
    ///   - title: Overrides the header title. Defaults to `nil` (existing copy).
    ///   - subtitle: Overrides the header subtitle. Defaults to `nil` (existing copy).
    ///   - systemImageName: Overrides the header icon with an SF Symbol. Defaults to `nil`.
    ///   - footerActions: Up to two text actions below the tier rows; each runs its closure and
    ///     dismisses the drawer. Defaults to none.
    ///   - productProvider: The product provider. Defaults to `StoreKitProductProvider.live()`.
    ///   - onEvent: Receives funnel events on the main actor. Defaults to `nil`.
    ///
    /// ## Product ID Configuration
    ///
    /// Configure your tip products in App Store Connect with IDs like:
    /// - `com.example.tip.small`
    /// - `com.example.tip.medium`
    /// - `com.example.tip.large`
    ///
    /// Then pass them as an array to `productIDs`.
    ///
    /// ## Theming
    ///
    /// Customize the drawer's appearance by passing a custom theme:
    ///
    /// ```swift
    /// .buyMeCoffee(
    ///     isPresented: $showTipJar,
    ///     productIDs: ["com.example.tip.small", "com.example.tip.large"],
    ///     theme: myCustomTheme
    /// )
    /// ```
    public func buyMeCoffee(
        isPresented: Binding<Bool>,
        productIDs: [String],
        theme: BuyMeCoffeeTheme = .default,
        sortOrder: TipSortOrder = .ascending,
        headerLabels: DrawerHeaderLabels = .init(),
        emptyStateLabels: EmptyStateLabels = .init(),
        errorStateLabels: ErrorStateLabels = .init(),
        thankYouLabels: ThankYouLabels = .init(),
        detents: Set<PresentationDetent> = [.medium],
        title: String? = nil,
        subtitle: String? = nil,
        systemImageName: String? = nil,
        footerActions: [BuyMeCoffeeFooterAction] = [],
        productProvider: ProductProvider = StoreKitProductProvider.live(),
        onEvent: (@MainActor (BuyMeCoffeeEvent) -> Void)? = nil
    ) -> some View {
        modifier(
            BuyMeCoffeeViewModifier(
                isPresented: isPresented,
                productIDs: productIDs,
                theme: theme,
                sortOrder: sortOrder,
                headerLabels: headerLabels,
                emptyStateLabels: emptyStateLabels,
                errorStateLabels: errorStateLabels,
                thankYouLabels: thankYouLabels,
                detents: detents,
                title: title,
                subtitle: subtitle,
                systemImageName: systemImageName,
                footerActions: footerActions,
                productProvider: productProvider,
                onEvent: onEvent
            )
        )
    }
}
