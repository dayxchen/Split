import CoreGraphics
import Foundation

/// A piece of text found by OCR, with where it was on the page.
public struct TextFragment: Hashable, Sendable {
    public var text: String
    /// Position on the page, normalized to 0...1, with the origin at the **top-left** and y
    /// growing downward (reading order). The Vision service converts from Vision's
    /// bottom-left origin before handing text over.
    public var bounds: CGRect

    public init(text: String, bounds: CGRect) {
        self.text = text
        self.bounds = bounds
    }
}

/// Rebuilds a receipt's printed lines from OCR fragments.
///
/// Vision returns text as separate boxes, and on a receipt the item name and its price
/// are usually two boxes far apart on the same row. Sorting the boxes by position alone
/// interleaves rows when the paper is slightly tilted. This groups boxes whose vertical
/// spans overlap into one row, then reads each row left to right, so "Burger" and "12.50"
/// become "Burger 12.50" again.
///
/// Pure and deterministic, so it's tested with synthetic boxes, without images or Vision.
public enum TextLineAssembler {
    /// How much two boxes must overlap vertically, as a fraction of the shorter one, to be
    /// on the same row. Half a line tolerates a tilted receipt without merging neighbors.
    static let minimumOverlap = 0.5

    /// Only the last few rows can still gain boxes: text sorted top to bottom never
    /// belongs to a row far above it.
    private static let openRowCount = 3

    private struct Row {
        var fragments: [TextFragment] = []
        var top = 0.0
        var bottom = 0.0

        /// The row's span is the average of its members' spans, so one tall or tilted box
        /// can't stretch the row over the next line.
        mutating func add(_ fragment: TextFragment) {
            fragments.append(fragment)
            let count = Double(fragments.count)
            top += (fragment.bounds.minY - top) / count
            bottom += (fragment.bounds.maxY - bottom) / count
        }

        func overlap(with box: CGRect) -> Double {
            let shared = min(bottom, box.maxY) - max(top, box.minY)
            let shorter = min(bottom - top, box.height)
            guard shorter > 0 else { return 0 }
            return max(shared, 0) / shorter
        }
    }

    public static func lines(from fragments: [TextFragment]) -> [String] {
        let sorted = fragments
            .filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            .sorted { ($0.bounds.midY, $0.bounds.minX) < ($1.bounds.midY, $1.bounds.minX) }

        var rows: [Row] = []
        for fragment in sorted {
            let candidates = rows.indices.suffix(openRowCount)
            let best = candidates.max { rows[$0].overlap(with: fragment.bounds) < rows[$1].overlap(with: fragment.bounds) }
            if let best, rows[best].overlap(with: fragment.bounds) >= minimumOverlap {
                rows[best].add(fragment)
            } else {
                var row = Row()
                row.add(fragment)
                rows.append(row)
            }
        }

        return rows.map { row in
            row.fragments
                .sorted { $0.bounds.minX < $1.bounds.minX }
                .map { $0.text.trimmingCharacters(in: .whitespaces) }
                .joined(separator: " ")
        }
    }
}
