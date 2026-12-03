import Foundation
import SplitKit

/// Turns a split into plain text for the share sheet, readable in any messaging app:
///
///     The Corner Diner · Dec 3, 2026
///     Total: $49.20
///
///     Ana Lopez: $18.32
///     • Grilled Chicken Club: $13.25
///     • 2× Coffee (shared by 3): $1.67
///     • Tax: $1.27
///     • Tip: $2.13
///
/// Plain text rather than an image or a PDF: it pastes into iMessage, WhatsApp or a
/// payment app's note field, and screen readers can read it.
struct SummaryTextFormatter {
    let formatter: MoneyFormatter

    func text(for result: SplitResult, title: String, date: Date) -> String {
        let dateText = date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(formatter.locale))
        var lines = [
            String(localized: "\(title) · \(dateText)"),
            String(localized: "Total: \(formatter.string(from: result.total))"),
        ]

        for share in result.shares {
            lines.append("")
            lines.append(String(localized: "\(share.person.name): \(formatter.string(from: share.total))"))
            for portion in share.portions {
                lines.append("• " + portionText(portion))
            }
            if result.tax != 0 {
                lines.append("• " + String(localized: "Tax: \(formatter.string(from: share.tax))"))
            }
            if result.tip != 0 {
                lines.append("• " + String(localized: "Tip: \(formatter.string(from: share.tip))"))
            }
        }
        return lines.joined(separator: "\n")
    }

    private func portionText(_ portion: ItemPortion) -> String {
        let amount = formatter.string(from: portion.amount)
        let name = portion.item.displayName
        return portion.isShared
            ? String(localized: "\(name) (shared by \(portion.sharedWith)): \(amount)")
            : String(localized: "\(name): \(amount)")
    }
}
