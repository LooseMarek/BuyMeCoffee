import XCTest
import SwiftUI
@testable import BuyMeCoffee

/// Controllable provider: records calls and returns scripted outcomes.
private final class FakeProvider: ProductProvider, @unchecked Sendable {
    var products: [TipProduct]
    var fetchError: Error?
    var purchaseResult: Result<PurchaseReceipt, Error>
    let updates: AsyncStream<PurchaseReceipt>
    let updatesContinuation: AsyncStream<PurchaseReceipt>.Continuation

    init(
        products: [TipProduct] = FakeProvider.sample,
        fetchError: Error? = nil,
        purchaseResult: Result<PurchaseReceipt, Error> = .success(
            PurchaseReceipt(productID: "small", transactionID: "tx-1", price: 0.99, currencyCode: "USD")
        )
    ) {
        self.products = products
        self.fetchError = fetchError
        self.purchaseResult = purchaseResult
        (updates, updatesContinuation) = AsyncStream.makeStream()
    }

    static let sample = [
        TipProduct(id: "small", displayName: "Small", description: "", displayPrice: "$0.99", price: 0.99),
        TipProduct(id: "large", displayName: "Large", description: "", displayPrice: "$2.99", price: 2.99),
    ]

    func fetchProducts(productIDs: [String]) async throws -> [TipProduct] {
        if let fetchError { throw fetchError }
        return products
    }

    func purchase(_ product: TipProduct) async throws {
        _ = try await purchaseWithReceipt(product)
    }

    func purchaseWithReceipt(_ product: TipProduct) async throws -> PurchaseReceipt {
        try purchaseResult.get()
    }

    func transactionUpdates(productIDs: [String]) -> AsyncStream<PurchaseReceipt> { updates }
}

@MainActor
private final class EventRecorder {
    var events: [BuyMeCoffeeEvent] = []
    var handler: @MainActor (BuyMeCoffeeEvent) -> Void { { [self] in events.append($0) } }
}

@MainActor
final class BuyMeCoffeeEventTests: XCTestCase {

    private func makeViewModel(_ provider: FakeProvider, recorder: EventRecorder) -> TipListViewModel {
        TipListViewModel(provider: provider, productIDs: ["small", "large"], onEvent: recorder.handler)
    }

    private var small: TipProduct { FakeProvider.sample[0] }

    // MARK: - Individual events

    func testViewedFiresOncePerViewModel() {
        let recorder = EventRecorder()
        let viewModel = makeViewModel(FakeProvider(), recorder: recorder)
        viewModel.reportViewed()
        viewModel.reportViewed()
        XCTAssertEqual(recorder.events, [.viewed])
    }

    func testStateChangedLoaded() async {
        let recorder = EventRecorder()
        await makeViewModel(FakeProvider(), recorder: recorder).fetchProducts()
        XCTAssertEqual(recorder.events, [.stateChanged(state: .loaded, productCount: 2)])
    }

    func testStateChangedEmpty() async {
        let recorder = EventRecorder()
        await makeViewModel(FakeProvider(products: []), recorder: recorder).fetchProducts()
        XCTAssertEqual(recorder.events, [.stateChanged(state: .empty, productCount: 0)])
    }

    func testStateChangedError() async {
        struct Boom: Error {}
        let recorder = EventRecorder()
        await makeViewModel(FakeProvider(fetchError: Boom()), recorder: recorder).fetchProducts()
        XCTAssertEqual(recorder.events, [.stateChanged(state: .error, productCount: 0)])
    }

    func testPurchaseSucceededCarriesReceiptData() async {
        let recorder = EventRecorder()
        let viewModel = makeViewModel(FakeProvider(), recorder: recorder)
        await viewModel.purchase(small)
        XCTAssertEqual(recorder.events, [
            .tierSelected(productID: "small"),
            .purchaseSucceeded(productID: "small", transactionID: "tx-1", price: 0.99, currencyCode: "USD"),
        ])
        XCTAssertEqual(viewModel.state, .thankYou)
    }

    func testPurchaseCancelledOrderAndStaysLoaded() async {
        let recorder = EventRecorder()
        let viewModel = makeViewModel(FakeProvider(purchaseResult: .failure(PurchaseError.cancelled)), recorder: recorder)
        await viewModel.fetchProducts()
        recorder.events.removeAll()

        await viewModel.purchase(small)

        XCTAssertEqual(recorder.events, [.tierSelected(productID: "small"), .purchaseCancelled(productID: "small")])
        guard case .loaded = viewModel.state else { return XCTFail("Expected .loaded, got \(viewModel.state)") }
    }

    func testPurchasePending() async {
        let recorder = EventRecorder()
        let viewModel = makeViewModel(FakeProvider(purchaseResult: .failure(PurchaseError.pending)), recorder: recorder)
        await viewModel.purchase(small)
        XCTAssertEqual(recorder.events, [.tierSelected(productID: "small"), .purchasePending(productID: "small")])
    }

    func testPurchaseFailed() async {
        struct Boom: Error {}
        let recorder = EventRecorder()
        let viewModel = makeViewModel(FakeProvider(purchaseResult: .failure(PurchaseError.failed(Boom()))), recorder: recorder)
        await viewModel.purchase(small)
        XCTAssertEqual(recorder.events, [.tierSelected(productID: "small"), .purchaseFailed(productID: "small")])
    }

    func testPurchaseWithLegacyProviderStillSucceeds() async {
        // A provider that only implements the original protocol requirements.
        let recorder = EventRecorder()
        let viewModel = TipListViewModel(
            provider: MockProductProvider(products: FakeProvider.sample), productIDs: [], onEvent: recorder.handler
        )
        await viewModel.purchase(small)
        XCTAssertEqual(recorder.events, [
            .tierSelected(productID: "small"),
            .purchaseSucceeded(productID: "small", transactionID: "", price: 0.99, currencyCode: ""),
        ])
    }

    // MARK: - Dismissal

    func testDismissedWithoutSelection() async {
        let recorder = EventRecorder()
        let viewModel = makeViewModel(FakeProvider(), recorder: recorder)
        await viewModel.fetchProducts()
        recorder.events.removeAll()

        viewModel.reportDismissed()
        viewModel.reportDismissed()

        XCTAssertEqual(recorder.events, [.dismissed(stateAtDismiss: "loaded", hadSelection: false, purchased: false)])
    }

    func testDismissedAfterCancelledSelection() async {
        let recorder = EventRecorder()
        let viewModel = makeViewModel(FakeProvider(purchaseResult: .failure(PurchaseError.cancelled)), recorder: recorder)
        await viewModel.fetchProducts()
        await viewModel.purchase(small)
        recorder.events.removeAll()

        viewModel.reportDismissed()

        XCTAssertEqual(recorder.events, [.dismissed(stateAtDismiss: "loaded", hadSelection: true, purchased: false)])
    }

    func testDismissedAfterPurchase() async {
        let recorder = EventRecorder()
        let viewModel = makeViewModel(FakeProvider(), recorder: recorder)
        await viewModel.purchase(small)
        recorder.events.removeAll()

        viewModel.reportDismissed()

        XCTAssertEqual(recorder.events, [.dismissed(stateAtDismiss: "thankYou", hadSelection: true, purchased: true)])
    }

    // MARK: - Transaction updates

    func testTransactionUpdateIsReportedOnceAndShowsThankYou() async {
        let recorder = EventRecorder()
        let provider = FakeProvider()
        let viewModel = makeViewModel(provider, recorder: recorder)
        let receipt = PurchaseReceipt(productID: "large", transactionID: "tx-9", price: 2.99, currencyCode: "EUR")

        let observer = Task { await viewModel.observeTransactionUpdates() }
        provider.updatesContinuation.yield(receipt)
        provider.updatesContinuation.yield(receipt) // duplicate delivery
        provider.updatesContinuation.finish()
        await observer.value

        XCTAssertEqual(recorder.events, [
            .purchaseSucceeded(productID: "large", transactionID: "tx-9", price: 2.99, currencyCode: "EUR"),
        ])
        XCTAssertEqual(viewModel.state, .thankYou)
    }

    func testDirectPurchaseAndUpdateForSameTransactionReportOnce() async {
        let recorder = EventRecorder()
        let provider = FakeProvider()
        let viewModel = makeViewModel(provider, recorder: recorder)
        await viewModel.purchase(small)

        provider.updatesContinuation.yield(PurchaseReceipt(productID: "small", transactionID: "tx-1", price: 0.99, currencyCode: "USD"))
        provider.updatesContinuation.finish()
        await viewModel.observeTransactionUpdates()

        XCTAssertEqual(recorder.events.filter { if case .purchaseSucceeded = $0 { true } else { false } }.count, 1)
    }

    // MARK: - Defaults & parameters

    func testDefaultsAreUnchanged() {
        let view = BuyMeCoffeeView(provider: FakeProvider(), productIDs: [])
        XCTAssertNil(view.title)
        XCTAssertNil(view.subtitle)
        XCTAssertNil(view.systemImageName)
        XCTAssertTrue(view.footerActions.isEmpty)
        XCTAssertNil(view.onEvent)

        let modifier = BuyMeCoffeeViewModifier(
            isPresented: .constant(false), productIDs: [], theme: .default, sortOrder: .ascending,
            headerLabels: .init(), emptyStateLabels: .init(), errorStateLabels: .init(), thankYouLabels: .init()
        )
        XCTAssertEqual(modifier.detents, [.medium])
        XCTAssertNil(modifier.onEvent)
        XCTAssertTrue(modifier.footerActions.isEmpty)
    }

    func testHeaderOverrideKeepsDefaultsWhenNil() {
        let labels = DrawerHeaderLabels().overriding(title: nil, subtitle: nil, systemImageName: nil)
        XCTAssertEqual(labels.title, "Buy Me a Coffee")
        XCTAssertEqual(labels.subtitle, "Support my work with a small tip")
    }

    func testHeaderOverrideReplacesProvidedValuesOnly() {
        let labels = DrawerHeaderLabels(title: "Custom")
            .overriding(title: nil, subtitle: "Thanks again", systemImageName: "heart.fill")
        XCTAssertEqual(labels.title, "Custom")
        XCTAssertEqual(labels.subtitle, "Thanks again")
    }

    func testModifierThreadsNewParametersToDrawer() {
        let provider = FakeProvider()
        let modifier = BuyMeCoffeeViewModifier(
            isPresented: .constant(false), productIDs: ["small"], theme: .default, sortOrder: .ascending,
            headerLabels: .init(), emptyStateLabels: .init(), errorStateLabels: .init(), thankYouLabels: .init(),
            detents: [.medium, .large], title: "T", subtitle: "S", systemImageName: "heart",
            footerActions: [BuyMeCoffeeFooterAction(title: "Maybe later", action: {})],
            productProvider: provider, onEvent: { _ in }
        )
        let drawer = modifier.makeDrawerView()
        XCTAssertEqual(modifier.detents, [.medium, .large])
        XCTAssertEqual(drawer.title, "T")
        XCTAssertEqual(drawer.subtitle, "S")
        XCTAssertEqual(drawer.systemImageName, "heart")
        XCTAssertEqual(drawer.footerActions.map(\.title), ["Maybe later"])
        XCTAssertNotNil(drawer.onEvent)
    }

    func testInlineViewAcceptsInjectedProviderAndEvents() {
        let view = BuyMeCoffeeInlineView(
            productProvider: FakeProvider(), productIDs: ["small"], title: "T", onEvent: { _ in }
        )
        XCTAssertEqual(view.title, "T")
        XCTAssertNotNil(view.onEvent)
    }

    // MARK: - Footer actions

    func testFooterActionRunsClosureThenDismisses() {
        var order: [String] = []
        let action = BuyMeCoffeeFooterAction(title: "Maybe later") { order.append("action") }
        FooterActionsView(actions: [action], onDismiss: { order.append("dismiss") }).perform(action)
        XCTAssertEqual(order, ["action", "dismiss"])
    }

    func testFooterActionsAreCappedAtTwo() {
        XCTAssertEqual(FooterActionsView.maximumActions, 2)
    }
}
