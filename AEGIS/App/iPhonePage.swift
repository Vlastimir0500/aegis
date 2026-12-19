#if os(iOS)
import SwiftUI

struct iPhonePage<Content: View>: View {
    let area: String
    let spacing: CGFloat
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: spacing) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, typeSize.isAccessibilitySize ? 12 : 16)
                .padding(.vertical, 16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .mobileScroll(area)
        .topRule()
        // A scroll view that touches the bar grows behind it.
        .padding(.top, 8)
        .background(Color.paper.ignoresSafeArea())
    }
}
#endif
