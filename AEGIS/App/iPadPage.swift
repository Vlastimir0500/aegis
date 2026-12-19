#if os(iOS)
import SwiftUI

struct iPadPage<Content: View>: View {
    let area: String
    let spacing: CGFloat
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        ScrollView(.vertical) {
            Group {
                if ProcessInfo.processInfo.arguments.contains("--probe-eager") {
                    VStack(alignment: .leading, spacing: spacing) { content }
                } else {
                    LazyVStack(alignment: .leading, spacing: spacing) { content }
                }
            }
            .padding(.horizontal, width == .compact ? 16 : 28)
            .padding(.vertical, width == .compact ? 16 : 22)
            .frame(maxWidth: typeSize.isAccessibilitySize ? 860 : 712)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .mobileScroll(area)
        .padding(.top, 12)
        .background(Color.paper.ignoresSafeArea())
    }
}
#endif
