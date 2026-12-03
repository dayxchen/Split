import SplitKit
import UIKit

/// The badge at the start of each item row on the Assign screen, so who has what can be
/// seen at a glance:
/// - **Unassigned**: a dashed orange ring.
/// - **One person**: their colored initials.
/// - **Shared**: a ring split into one arc per person in their colors, with the head
///   count in the middle.
///
/// Always the same size, so item names line up however many people share an item.
/// Decorative for VoiceOver; the cell's label already says who shares the item.
final class AssigneeBadgeView: UIView {
    var assignees: [Person] = [] {
        didSet {
            guard assignees != oldValue else { return }
            update()
        }
    }

    private let label = UILabel()
    private let baseDiameter: CGFloat = 34
    private let ringWidth: CGFloat = 4

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw

        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.7),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)

        update()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
            self.update()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A quick scale-up and settle, to draw the eye to a change. Skipped with Reduce
    /// Motion, where the color change alone shows what happened.
    func pop() {
        guard !UIAccessibility.isReduceMotionEnabled, window != nil else { return }
        transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(
            withDuration: 0.35,
            delay: 0,
            usingSpringWithDamping: 0.5,
            initialSpringVelocity: 0.8,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            self.transform = .identity
        }
    }

    private var diameter: CGFloat {
        UIFontMetrics(forTextStyle: .body).scaledValue(for: baseDiameter, compatibleWith: traitCollection)
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: diameter, height: diameter)
    }

    private func update() {
        let font = UIFont.systemFont(ofSize: diameter * 0.38, weight: .semibold)
        label.font = font
        switch assignees.count {
        case 0:
            label.text = nil
        case 1:
            label.text = assignees[0].initials
            label.textColor = assignees[0].color.foregroundColor
        default:
            label.text = assignees.count.formatted()
            label.textColor = .label
        }
        invalidateIntrinsicContentSize()
        setNeedsDisplay()
    }

    // UIKit sets the current trait collection while drawing, so the dynamic system colors
    // below resolve for light or dark mode, and a mode change redraws the view.
    override func draw(_ rect: CGRect) {
        let inset = ringWidth / 2
        let circle = bounds.insetBy(dx: inset, dy: inset)

        switch assignees.count {
        case 0:
            let ring = UIBezierPath(ovalIn: circle)
            ring.lineWidth = 2
            ring.setLineDash([4, 3], count: 2, phase: 0)
            UIColor.systemOrange.setStroke()
            ring.stroke()

        case 1:
            assignees[0].color.uiColor.setFill()
            UIBezierPath(ovalIn: bounds).fill()

        default:
            UIColor.tertiarySystemFill.setFill()
            UIBezierPath(ovalIn: circle).fill()

            // One arc per person, starting at 12 o'clock, with a small gap between arcs.
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let radius = circle.width / 2
            let step = 2 * CGFloat.pi / CGFloat(assignees.count)
            let gap = min(0.18, step * 0.25)
            for (index, assignee) in assignees.enumerated() {
                let start = -CGFloat.pi / 2 + step * CGFloat(index) + gap / 2
                let arc = UIBezierPath(
                    arcCenter: center,
                    radius: radius,
                    startAngle: start,
                    endAngle: start + step - gap,
                    clockwise: true
                )
                arc.lineWidth = ringWidth
                arc.lineCapStyle = .round
                assignee.color.uiColor.setStroke()
                arc.stroke()
            }
        }
    }
}
