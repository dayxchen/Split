import UIKit

extension UIColor {
    /// Orange for small warning text, such as "Not assigned". `systemOrange` on a white
    /// background is about 2.2:1 contrast, too faint for text, so light mode uses a deeper
    /// orange that passes WCAG AA (4.5:1). Dark mode keeps the system orange, which already
    /// reads well on black.
    static let warningText = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? .systemOrange
            : UIColor(red: 0.70, green: 0.33, blue: 0.0, alpha: 1)
    }
}
