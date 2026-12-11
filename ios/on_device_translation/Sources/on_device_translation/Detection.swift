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

extension Detection {
  /// `{text, maxCandidates, hints?: {code: weight}, constraints?: [code]}` →
  /// `{dominantLanguage, candidates: [{language, confidence}]}`.
  static func detect(_ args: [String: Any]) throws -> [String: Any] {
    let text = try args.string("text")
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw PluginError.nothingToTranslate()
    }
    let recognizer = NLLanguageRecognizer()
    if let hints = args["hints"] as? [String: Any] {
      var map: [NLLanguage: Double] = [:]
      for (code, weight) in hints {
        if let w = (weight as? NSNumber)?.doubleValue { map[NLLanguage(rawValue: code)] = w }
      }
      recognizer.languageHints = map
    }
    if let constraints = args["constraints"] as? [String], !constraints.isEmpty {
      recognizer.languageConstraints = constraints.map { NLLanguage(rawValue: $0) }
    }
    recognizer.processString(text)
    let max = (args["maxCandidates"] as? NSNumber)?.intValue ?? 3
    let candidates = recognizer.languageHypotheses(withMaximum: Swift.max(1, max))
      .filter { $0.key != .undetermined }
      .sorted { $0.value > $1.value }
      .map { ["language": $0.key.rawValue, "confidence": $0.value] as [String: Any] }
    let dominant = recognizer.dominantLanguage.flatMap { $0 == .undetermined ? nil : $0.rawValue }
    return ["dominantLanguage": dominant ?? NSNull(), "candidates": candidates]
  }
}
