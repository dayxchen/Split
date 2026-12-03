import Foundation

/// Turns OCR text from a receipt into items and totals.
///
/// A small rule-based pipeline, deterministic and easy to unit test:
///
/// 1. **Normalize** each line and fix common OCR misreads in prices (`ReceiptTextNormalizer`).
/// 2. **Split** each line into a label and a trailing price (`PriceMatcher`). Lines without
///    a price are either noise (addresses, phone numbers, "thank you"…), which is dropped,
///    or a label whose price might come later.
/// 3. **Pair** price-only lines with the labels just before them. Vision reads in columns
///    as often as in rows, so a receipt can come back as five names followed by five prices.
/// 4. **Classify** each priced label as an item, discount, subtotal, tax, tip, total or
///    something to ignore (`ReceiptLineClassifier`).
/// 5. **Assemble** the result: items stop at the first total, so card slips and "change
///    due" lines below it are never read as items.
///
/// Rules were chosen over a trained model because they run instantly on device, need no
/// training data, and a bad parse can be reproduced and fixed with a failing test.
public struct ReceiptParser: Sendable {
    public init() {}

    public func parse(_ text: String) -> ParsedReceipt {
        parse(lines: text.components(separatedBy: .newlines))
    }

    public func parse(lines rawLines: [String]) -> ParsedReceipt {
        let lines = rawLines.map(ReceiptTextNormalizer.normalize)
        let tipGuideLines = tipGuideLineIndices(in: lines)

        var pairing = LabelPricePairing()
        for (index, line) in lines.enumerated() where !line.isEmpty && !tipGuideLines.contains(index) {
            if let match = PriceMatcher.match(line) {
                if match.isPriceOnly {
                    pairing.addPriceOnly(match.amount)
                } else {
                    pairing.addPricedLine(index: index, label: match.label, amount: match.amount)
                }
            } else {
                pairing.addTextLine(index: index, text: line, isNoise: ReceiptLineClassifier.isNoise(line))
            }
        }
        pairing.finish()

        var receipt = assemble(pairing.entries.sorted { $0.index < $1.index })
        receipt.merchantName = merchantName(from: pairing, firstItemIndex: firstItemIndex(in: pairing.entries))
        return receipt
    }

    // MARK: - Assembly

    private func assemble(_ entries: [PricedEntry]) -> ParsedReceipt {
        var receipt = ParsedReceipt()
        var subtotals: [Decimal] = []
        var taxes: [Decimal] = []
        var tips: [Decimal] = []
        var totals: [Decimal] = []

        for entry in entries {
            // After the first total, only tip and a new total (which includes the tip) count.
            // Everything else down there is payment details.
            let pastTotal = !totals.isEmpty
            switch ReceiptLineClassifier.kind(ofPricedLabel: entry.label) {
            case .subtotal where !pastTotal:
                subtotals.append(entry.amount)
            case .tax where !pastTotal:
                taxes.append(entry.amount)
            case .tip:
                tips.append(entry.amount)
            case .total:
                totals.append(entry.amount)
            case .discount where !pastTotal:
                let name = ItemNameCleaner.displayName(entry.label)
                receipt.items.append(ParsedItem(name: name, price: -abs(entry.amount)))
            case .item where !pastTotal && entry.amount != 0:
                // $0.00 lines are almost always modifiers ("No onions 0.00"), so they're skipped.
                let cleaned = ItemNameCleaner.clean(entry.label)
                guard !cleaned.name.isEmpty else { continue }
                receipt.items.append(ParsedItem(name: cleaned.name, quantity: cleaned.quantity, price: entry.amount))
            default:
                continue
            }
        }

        // Partial subtotals ("Food subtotal", "Bar subtotal") are smaller than the real one.
        // Several totals usually means one before the tip and one after, so take the largest.
        receipt.subtotal = subtotals.max()
        receipt.tax = taxes.isEmpty ? nil : taxes.sum()
        receipt.tip = tips.isEmpty ? nil : tips.sum()
        receipt.total = totals.max()
        return receipt
    }

    private func firstItemIndex(in entries: [PricedEntry]) -> Int? {
        entries
            .filter {
                let kind = ReceiptLineClassifier.kind(ofPricedLabel: $0.label)
                return kind == .item || kind == .discount
            }
            .map(\.index)
            .min()
    }

    /// The first remaining line of text above the items, such as "THE CORNER DINER".
    private func merchantName(from pairing: LabelPricePairing, firstItemIndex: Int?) -> String? {
        pairing.unpairedTextLines
            .first { line in
                line.index < (firstItemIndex ?? .max)
                    && line.text.filter(\.isLetter).count >= 2
                    && !ReceiptLineClassifier.isSummaryLabel(line.text)
            }
            .map { ItemNameCleaner.displayName($0.text) }
    }

    /// "Suggested tip" tables (`18% = $9.36`, `20% = $10.40`, …) look like tip lines. They
    /// come in groups, while an applied auto-gratuity (`18% Service Charge 12.60`) stands
    /// alone, so a percentage line is only treated as a guide when its neighbor is one too.
    private func tipGuideLineIndices(in lines: [String]) -> Set<Int> {
        let percentLines = lines.indices.filter { ReceiptLineClassifier.startsWithPercentage(lines[$0]) }
        let percentSet = Set(percentLines)
        return Set(percentLines.filter { percentSet.contains($0 - 1) || percentSet.contains($0 + 1) })
    }
}

// MARK: - Pairing labels with prices

/// A label and the amount that belongs to it, at the label's position on the receipt.
struct PricedEntry: Hashable {
    let index: Int
    let label: String
    let amount: Decimal
}

/// Matches labels with prices that OCR returned on separate lines.
///
/// Labels without a price wait in `pending`. When a run of price-only lines ends, the run's
/// prices go to the labels just before it, in order. Taking the *last* labels matters:
/// the merchant name or a stray header above the items shouldn't take the first price.
struct LabelPricePairing {
    struct TextLine: Hashable {
        let index: Int
        let text: String
    }

    private(set) var entries: [PricedEntry] = []
    private(set) var unpairedTextLines: [TextLine] = []
    private var pending: [TextLine] = []
    private var priceRun: [Decimal] = []

    mutating func addPriceOnly(_ amount: Decimal) {
        priceRun.append(amount)
    }

    mutating func addPricedLine(index: Int, label: String, amount: Decimal) {
        flushPriceRun()
        // A complete line ends whatever came before; older labels can't pair across it.
        unpairedTextLines += pending
        pending.removeAll()
        entries.append(PricedEntry(index: index, label: label, amount: amount))
    }

    mutating func addTextLine(index: Int, text: String, isNoise: Bool) {
        flushPriceRun()
        guard !isNoise else { return }
        pending.append(TextLine(index: index, text: text))
    }

    mutating func finish() {
        flushPriceRun()
        unpairedTextLines += pending
        pending.removeAll()
        unpairedTextLines.sort { $0.index < $1.index }
    }

    private mutating func flushPriceRun() {
        guard !priceRun.isEmpty else { return }
        let count = min(priceRun.count, pending.count)
        let labels = pending.suffix(count)
        for (label, amount) in zip(labels, priceRun.prefix(count)) {
            entries.append(PricedEntry(index: label.index, label: label.text, amount: amount))
        }
        unpairedTextLines += pending.dropLast(count)
        pending.removeAll()
        priceRun.removeAll()
    }
}
