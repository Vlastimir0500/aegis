import Foundation

/// Reads contrast from the captured screen, independently of Apple's audit.
/// It uses no XCTest or UIKit so the same arithmetic runs in the portable gates.
struct PixelContrast {
    /// Opaque RGBA rows, as drawn on the screen.
    let pixels: [UInt8]
    let width, height: Int

    struct Reading: Equatable {
        /// The weakest line of words. One faint line cannot hide behind a strong one.
        let weakest: Double
        let lines: Int
    }

    /// WCAG 2.2 level AA for body text. Large text needs only 3, but the app
    /// holds all of its words to the stricter value.
    static let required = 4.5
    /// Anything closer to the paper than this is a tint, not a mark.
    static let mark = 1.3
    /// Strokes are a few pixels wide. Isolated pixels are not evidence of ink.
    static let core = 8

    init?(pixels: [UInt8], width: Int, height: Int) {
        guard width > 0, height > 0, pixels.count == width * height * 4 else { return nil }
        self.pixels = pixels
        self.width = width
        self.height = height
    }

    private static let linear: [Double] = (0...255).map { value in
        let v = Double(value) / 255
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }

    static func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    /// Nil means that no words could be found. Callers must treat it as a failure.
    func text(in frame: CGRect, scale: CGFloat) -> Reading? {
        let left = Int((frame.minX * scale).rounded(.up)), right = Int((frame.maxX * scale).rounded(.down))
        let top = Int((frame.minY * scale).rounded(.up)), bottom = Int((frame.maxY * scale).rounded(.down))
        guard left >= 0, top >= 0, right <= width, bottom <= height, right - left >= 4, bottom - top >= 4 else { return nil }

        // One pass over plain arrays. At the largest text size a frame holds
        // more than a million pixels, and every stop measures several frames.
        let columns = right - left, rowsInFrame = bottom - top
        var light = [Double](repeating: 0, count: columns * rowsInFrame)
        var counts = [Int](repeating: 0, count: 1 << 15), sums = [Double](repeating: 0, count: 1 << 15)
        pixels.withUnsafeBufferPointer { source in
            Self.linear.withUnsafeBufferPointer { linear in
                light.withUnsafeMutableBufferPointer { light in
                    for y in 0..<rowsInFrame {
                        var i = ((y + top) * width + left) * 4
                        for x in 0..<columns {
                            let r = Int(source[i]), g = Int(source[i + 1]), b = Int(source[i + 2])
                            let value = 0.2126 * linear[r] + 0.7152 * linear[g] + 0.0722 * linear[b]
                            let key = (r >> 3) << 10 | (g >> 3) << 5 | (b >> 3)
                            light[y * columns + x] = value
                            counts[key] += 1
                            sums[key] += value
                            i += 4
                        }
                    }
                }
            }
        }
        // The most common colour in the frame is its paper.
        guard let paper = counts.indices.max(by: { counts[$0] < counts[$1] }), counts[paper] > 0 else { return nil }
        let ground = sums[paper] / Double(counts[paper])
        // Marks are darker or lighter than the paper by more than a tint.
        let darker = (ground + 0.05) / Self.mark - 0.05, lighter = (ground + 0.05) * Self.mark - 0.05

        // Rows with marks form lines. Blank rows separate them.
        var lines: [Double] = [], strongest = [Double](repeating: 0, count: Self.core), rows = 0
        func close() {
            if rows >= 3, strongest[0] > 0 { lines.append(strongest[0]) }
            for k in strongest.indices { strongest[k] = 0 }
            rows = 0
        }
        for y in 0..<rowsInFrame {
            var marked = false
            for x in 0..<columns {
                let value = light[y * columns + x]
                guard value < darker || value > lighter else { continue }
                marked = true
                let ratio = Self.ratio(value, ground)
                guard ratio > strongest[0] else { continue }
                // Keep the strongest few in ascending order.
                var k = 0
                while k + 1 < strongest.count, strongest[k + 1] < ratio {
                    strongest[k] = strongest[k + 1]
                    k += 1
                }
                strongest[k] = ratio
            }
            if marked { rows += 1 } else { close() }
        }
        close()
        guard let weakest = lines.min() else { return nil }
        return Reading(weakest: weakest, lines: lines.count)
    }
}
