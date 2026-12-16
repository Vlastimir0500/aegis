import Foundation

/// Keep a short passage together when a drag would leave its first lines
/// behind the navigation bar. Long messages must always scroll freely.
enum MessageViewport {
    static func restingTop(proposed: CGFloat, original: CGFloat, passage: CGRect,
                           height: CGFloat, contentHeight: CGFloat) -> CGFloat {
        let bottom = contentHeight - height
        guard proposed.isFinite, original.isFinite, height > 0, bottom > 0,
              !passage.isNull, !passage.isInfinite, !passage.isEmpty,
              passage.height <= height / 3, proposed > 0, proposed < bottom,
              proposed > passage.minY, proposed < passage.maxY else { return proposed }
        // A second drag from the aligned top must be able to move beyond it.
        if abs(original - passage.minY) <= 2 && proposed > original {
            return min(bottom, passage.maxY)
        }
        return max(0, passage.minY)
    }
}
