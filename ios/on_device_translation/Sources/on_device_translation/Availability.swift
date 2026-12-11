import Foundation
import Translation

/// `LanguageAvailability` wrappers.
enum Availability {
  static func supportedLanguages() async -> [String] {
    let languages = await LanguageAvailability().supportedLanguages
    var seen = Set<String>()
    return languages.map(\.bcp47).filter { seen.insert($0).inserted }.sorted()
  }

  static func status(source: String, target: String) async -> LanguageAvailability.Status {
    await LanguageAvailability().status(
      from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
  }

  static func status(forText text: String, target: String) async throws
    -> LanguageAvailability.Status
  {
    do {
      return try await LanguageAvailability().status(
        for: text, to: Locale.Language(identifier: target))
    } catch {
      throw PluginError.wrap(error, target: target)
    }
  }
}

extension LanguageAvailability.Status {
  var dartName: String {
    switch self {
    case .installed: return "installed"
    case .supported: return "supported"
    case .unsupported: return "unsupported"
    @unknown default: return "unsupported"
    }
  }
}
