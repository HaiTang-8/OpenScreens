import SwiftUI

/// A row of Settings that leaves the app: its words as the rows around it
/// have theirs, and an arrow at the end that says where it goes.
///
/// The colours are named outright. Inside a link, "primary" and "secondary"
/// are shades of the link's own colour.
struct OutsideLinkLabel<Title: View, Icon: View>: View {
    @ViewBuilder var title: Title
    @ViewBuilder var icon: Icon

    var body: some View {
        Label {
            HStack(spacing: 8) {
                title
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .accessibilityHidden(true)
            }
        } icon: {
            icon
        }
    }
}
