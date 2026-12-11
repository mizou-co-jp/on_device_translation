import Foundation
import Translation

/// Language data downloads (`TranslationSession.prepareTranslation()`).
enum Downloads {
  /// Asks the user to download the data for `source` → `target` when it is
  /// not installed yet, and returns the pair's status afterwards
  /// (`supported` when the user declined). Throws `cancelled` only when the
  /// caller's task was cancelled.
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
      // The Dart call itself was cancelled: report that.
      if Task.isCancelled { throw PluginError.cancelled() }
      // The user dismissed or declined the download sheet: not an error;
      // report the pair's current status instead.
      guard isDeclined(error) else {
        throw PluginError.wrap(error, source: source, target: target)
      }
    }
    return await Availability.status(source: source, target: target, strategy: strategy).dartName
  }

  /// Errors `prepareTranslation()` throws when the user cancels or declines
  /// the download.
  private static func isDeclined(_ error: Error) -> Bool {
    if error is CancellationError { return true }
    if TranslationError.alreadyCancelled ~= error { return true }
    if let e = error as? PluginError, e.code == "cancelled" { return true }
    return false
  }
}
