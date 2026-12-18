#if os(iOS)
import SwiftUI

/// The window can be narrow, split or resized with a hardware keyboard.
/// Keep the scroll surface inside the space allocated to this pane.
struct iPadReadingBounds: ViewModifier {
    func body(content: Content) -> some View {
        GeometryReader { pane in
            let top: CGFloat = pane.size.height > 600 ? 12 : 6
            let bottom: CGFloat = pane.size.height > 600 ? 8 : 4
            content
                .scrollDismissesKeyboard(.interactively)
                .frame(width: pane.size.width, height: max(0, pane.size.height - top - bottom))
                .clipped()
                .padding(.top, top)
                .padding(.bottom, bottom)
        }
        .background(Color.paper.ignoresSafeArea(.container))
    }
}

struct iPadPage<Content: View>: View {
    let area: String
    let spacing: CGFloat
    let passage: CGRect
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: spacing) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, width == .compact ? 16 : 28)
                .padding(.vertical, width == .compact ? 16 : 22)
                .frame(maxWidth: typeSize.isAccessibilitySize ? 860 : 712)
                .frame(maxWidth: .infinity)
                .coordinateSpace(name: "aegisPageContent")
        }
        .scrollTargetBehavior(ReadingPosition(passage: passage))
        .mobileScroll(area)
        .modifier(iPadReadingBounds())
    }

    /// Keep the highlighted paragraph intact without moving the subsequent
    /// guide cards as a unit on the larger reading surface.
    private struct ReadingPosition: ScrollTargetBehavior {
        let passage: CGRect

        func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
            target.rect.origin.y = MessageViewport.restingTop(
                proposed: target.rect.minY, original: context.originalTarget.rect.minY,
                passage: passage, height: context.containerSize.height,
                contentHeight: context.contentSize.height)
        }
    }
}
#endif
