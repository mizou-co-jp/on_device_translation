import Foundation
import NaturalLanguage

/// `NLLanguageRecognizer` wrappers.
enum Detection {
  /// The dominant language of `text` as a BCP-47 code (`en`, `ja`,
  /// `zh-Hans`), or `nil` when it cannot be identified.
  static func dominantLanguage(_ text: String) -> String? {
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(text)
    guard let language = recognizer.dominantLanguage, language != .undetermined else { return nil }
    return language.rawValue
  }
}
