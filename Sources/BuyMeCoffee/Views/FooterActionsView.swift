import SwiftUI

/// Up to two low-emphasis text actions rendered below the tier rows.
struct FooterActionsView: View {

    static let maximumActions = 2

    @Environment(\.buyMeCoffeeTheme) private var theme

    let actions: [BuyMeCoffeeFooterAction]
    /// Called after an action's closure ran, to dismiss the drawer.
    let onDismiss: () -> Void

    /// Runs the host closure, then dismisses.
    func perform(_ footerAction: BuyMeCoffeeFooterAction) {
        footerAction.action()
        onDismiss()
    }

    private var visibleActions: [BuyMeCoffeeFooterAction] {
        Array(actions.prefix(Self.maximumActions))
    }

    /// Side by side when they fit on one line; stacked vertically only when they don't.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) {
                actionButtons(singleLine: true)
            }
            .frame(maxWidth: .infinity)

            VStack(spacing: 0) {
                actionButtons(singleLine: false)
            }
        }
    }

    /// In the horizontal layout the titles must not wrap or truncate, so `ViewThatFits` rejects
    /// that layout (and falls back to the vertical one) as soon as a title doesn't fit.
    private func actionButtons(singleLine: Bool) -> some View {
        ForEach(Array(visibleActions.enumerated()), id: \.offset) { _, footerAction in
            Button {
                perform(footerAction)
            } label: {
                Text(footerAction.title)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(theme.secondaryTextColor)
                    .lineLimit(singleLine ? 1 : nil)
                    .fixedSize(horizontal: singleLine, vertical: false)
                    .frame(maxWidth: singleLine ? nil : .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
