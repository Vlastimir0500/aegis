#if os(iOS)
import SwiftUI

struct iPhonePage<Content: View>: View {
    let area: String
    let spacing: CGFloat
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView(.vertical) {
            Group {
                if ProcessInfo.processInfo.arguments.contains("--probe-eager") {
                    VStack(alignment: .leading, spacing: spacing) { content }
                } else {
                    LazyVStack(alignment: .leading, spacing: spacing) { content }
                }
            }
            .padding(.horizontal, typeSize.isAccessibilitySize ? 12 : 16)
            .padding(.vertical, 16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .mobileScroll(area)
        .padding(.top, 8)
        .background(Color.paper.ignoresSafeArea())
    }
}
#endif
