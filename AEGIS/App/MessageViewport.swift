import Foundation

/// Keep a short passage together when a drag would leave its first lines
/// behind the navigation bar. Long messages must always scroll freely.
enum MessageViewport {
    static func restingTop(proposed: CGFloat, original: CGFloat, passage: CGRect,
                           height: CGFloat, contentHeight: CGFloat,
                           cueInstruction: CGRect = .null, topInset: CGFloat = 0) -> CGFloat {
        let bottom = contentHeight - height
        guard proposed.isFinite, original.isFinite, height > 0, bottom > 0,
              !passage.isNull, !passage.isInfinite, !passage.isEmpty,
              passage.height <= height / 3, proposed > 0, proposed < bottom,
              proposed > passage.minY else { return proposed }
        // On a phone the heading and its instruction can still be in the
        // scroll view's frame but concealed by the opaque navigation bar.
        // Keep them with their short example until the whole group passes
        // above the bar. Leave large text and long examples free to scroll.
        var end = passage.maxY
        if !cueInstruction.isEmpty, !cueInstruction.isInfinite, cueInstruction.minY >= end,
           cueInstruction.maxY - passage.minY <= height / 2,
           topInset.isFinite, topInset >= 0, topInset <= height / 3 {
            end = cueInstruction.maxY + topInset
        }
        guard proposed < end else { return proposed }
        // A second drag from the aligned top must be able to move beyond it.
        if abs(original - passage.minY) <= 2 && proposed > original {
            return min(bottom, end)
        }
        return max(0, passage.minY)
    }
}
