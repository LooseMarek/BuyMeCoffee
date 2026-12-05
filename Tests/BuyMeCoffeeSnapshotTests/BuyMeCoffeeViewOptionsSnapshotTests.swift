import XCTest
import SnapshotTesting
import SwiftUI
@testable import BuyMeCoffee

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Snapshots for the 1.2.0 drawer options: footer actions and header override.
/// `named:` values carry an `options` prefix so basenames stay unique across classes.
@MainActor
final class BuyMeCoffeeViewOptionsSnapshotTests: XCTestCase {

    private let products = [
        TipProduct(id: "test.coffee.small", displayName: "Small Coffee", description: "A small cup", displayPrice: "$0.99", price: 0.99),
        TipProduct(id: "test.coffee.large", displayName: "Large Coffee", description: "A large cup", displayPrice: "$2.99", price: 2.99),
    ]

    private func makeDrawer(
        title: String? = nil,
        subtitle: String? = nil,
        systemImageName: String? = nil,
        footerActions: [BuyMeCoffeeFooterAction] = []
    ) -> BuyMeCoffeeView {
        let viewModel = TipListViewModel(provider: MockProductProvider(products: []), productIDs: [])
        viewModel.state = .loaded(products)
        return BuyMeCoffeeView(
            viewModel: viewModel,
            title: title,
            subtitle: subtitle,
            systemImageName: systemImageName,
            footerActions: footerActions
        )
    }

    private let footer = [
        BuyMeCoffeeFooterAction(title: "Maybe later", action: {}),
        BuyMeCoffeeFooterAction(title: "Don't ask again", action: {}),
    ]

    #if os(iOS)
    private func wrap(_ view: BuyMeCoffeeView) -> some View {
        ZStack(alignment: .bottom) {
            Color.gray.frame(width: 390, height: 844)
            view
                .frame(maxWidth: .infinity)
                .frame(height: 480)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(8)
        }
    }
    #endif

    #if os(macOS)
    private func wrap(_ view: BuyMeCoffeeView) -> some View {
        ZStack(alignment: .center) {
            Color.gray.frame(width: 800, height: 600)
            view
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .frame(width: 360, height: 540)
        }
    }
    #endif

    func testFooterActions_iOS() {
        #if os(iOS)
        let controller = UIHostingController(rootView: wrap(makeDrawer(footerActions: footer)))
        assertSnapshot(of: controller, as: .image, named: "optionsFooterActions-iOS")
        #endif
    }

    func testFooterActions_macOS() {
        #if os(macOS)
        let hostingView = NSHostingView(rootView: wrap(makeDrawer(footerActions: footer)))
        hostingView.frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        assertSnapshot(of: hostingView, as: .image, named: "optionsFooterActions-macOS")
        #endif
    }

    func testHeaderOverride_iOS() {
        #if os(iOS)
        let drawer = makeDrawer(title: "Thanks for the support!", subtitle: "Another tip is always welcome", systemImageName: "heart.fill")
        let controller = UIHostingController(rootView: wrap(drawer))
        assertSnapshot(of: controller, as: .image, named: "optionsHeaderOverride-iOS")
        #endif
    }

    func testHeaderOverride_macOS() {
        #if os(macOS)
        let drawer = makeDrawer(title: "Thanks for the support!", subtitle: "Another tip is always welcome", systemImageName: "heart.fill")
        let hostingView = NSHostingView(rootView: wrap(drawer))
        hostingView.frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        assertSnapshot(of: hostingView, as: .image, named: "optionsHeaderOverride-macOS")
        #endif
    }

    // MARK: - Footer fallback to vertical when titles don't fit on one line

    private let longFooter = [
        BuyMeCoffeeFooterAction(title: "Maybe later, remind me next week", action: {}),
        BuyMeCoffeeFooterAction(title: "Please don't ask me again", action: {}),
    ]

    func testFooterActionsVerticalFallback_iOS() {
        #if os(iOS)
        let controller = UIHostingController(rootView: wrap(makeDrawer(footerActions: longFooter)))
        assertSnapshot(of: controller, as: .image, named: "optionsFooterActionsVertical-iOS")
        #endif
    }

    func testFooterActionsVerticalFallback_macOS() {
        #if os(macOS)
        let hostingView = NSHostingView(rootView: wrap(makeDrawer(footerActions: longFooter)))
        hostingView.frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        assertSnapshot(of: hostingView, as: .image, named: "optionsFooterActionsVertical-macOS")
        #endif
    }
}
