import Foundation

extension String {
    /// A localized string with automatic grammar agreement, for counts:
    ///
    ///     String(inflecting: "^[\(count) item](inflect: true) left")  // "1 item left", "3 items left"
    ///
    /// Foundation picks the right plural ("1 person", "2 people") from the number, so the
    /// app needs no hand-written plural rules for English.
    init(inflecting value: String.LocalizationValue) {
        self = String(AttributedString(localized: value).characters)
    }
}
