import Foundation
import Translation

/// Language data downloads (`TranslationSession.prepareTranslation()`).
enum Downloads {
  /// Asks the user to download the data for `source` → `target` when it is
  /// not installed yet, and returns the pair's status afterwards.
  @MainActor
  static func prepare(source: String, target: String, strategy: String?) async throws -> String {
    switch await Availability.status(source: source, target: target, strategy: strategy) {
    case .installed:
      return LanguageAvailability.Status.installed.dartName
    case .unsupported:
      throw PluginError.unsupportedLanguage("pairing", source: source, target: target)
    default:
      break
    }
    let configuration = makeConfiguration(source: source, target: target, strategy: strategy)
    do {
      _ = try await HostedSession().run(configuration) { session in
        try await session.prepareTranslation()
        return NSNull()
      }
    } catch {
      throw PluginError.wrap(error, source: source, target: target)
    }
    return await Availability.status(source: source, target: target, strategy: strategy).dartName
  }
}
