import SplitKit
import UIKit

/// Maps SplitKit's color tokens to UIKit colors. The model stores only the token, so this
/// is the one place that decides what "blue" looks like.
extension PersonColor {
    /// A system color, so it adapts to light mode, dark mode and Increase Contrast.
    var uiColor: UIColor {
        switch self {
        case .blue: .systemBlue
        case .orange: .systemOrange
        case .green: .systemGreen
        case .purple: .systemPurple
        case .pink: .systemPink
        case .teal: .systemTeal
        case .yellow: .systemYellow
        case .red: .systemRed
        }
    }

    /// Text drawn on top of `uiColor`. White on the light colors (yellow, orange, teal) is
    /// hard to read, so those get dark text.
    var foregroundColor: UIColor {
        switch self {
        case .yellow, .orange, .teal: .black
        default: .white
        }
    }

    /// The color's name for VoiceOver and the color picker.
    var localizedName: String {
        switch self {
        case .blue: String(localized: "Blue")
        case .orange: String(localized: "Orange")
        case .green: String(localized: "Green")
        case .purple: String(localized: "Purple")
        case .pink: String(localized: "Pink")
        case .teal: String(localized: "Teal")
        case .yellow: String(localized: "Yellow")
        case .red: String(localized: "Red")
        }
    }
}
