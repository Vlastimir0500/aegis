#if os(iOS)
import SwiftUI

/// The navigation stack and the keyboard propose the safe space. Only the
/// paper extends beyond it. The scroll view has its own clipped frame.
struct iPhoneReadingBounds: ViewModifier {
    func body(content: Content) -> some View {
        GeometryReader { safe in
            let gap: CGFloat = safe.size.height < 360 ? 4 : 8
            content
                .scrollDismissesKeyboard(.immediately)
                .frame(width: safe.size.width, height: max(0, safe.size.height - 2 * gap))
                .clipped()
                .padding(.vertical, gap)
        }
        .background(Color.paper.ignoresSafeArea(.container))
    }
}

struct iPhonePage<Content: View>: View {
    let area: String
    let spacing: CGFloat
    let passage: CGRect
    let cueInstruction: CGRect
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
                .coordinateSpace(name: "aegisPageContent")
        }
        .scrollTargetBehavior(ReadingPosition(passage: passage, instruction: cueInstruction))
        .mobileScroll(area)
        .modifier(iPhoneReadingBounds())
    }

    /// Keep short explanations with their example. Never constrain a long
    /// passage or the user's ability to reach either scroll boundary.
    private struct ReadingPosition: ScrollTargetBehavior {
        let passage: CGRect
        let instruction: CGRect

        func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
            target.rect.origin.y = MessageViewport.restingTop(
                proposed: target.rect.minY, original: context.originalTarget.rect.minY,
                passage: passage, height: context.containerSize.height,
                contentHeight: context.contentSize.height, cueInstruction: instruction)
        }
    }
}
#endif
