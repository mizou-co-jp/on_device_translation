import Foundation
import Translation

/// Translation of single strings, batches and streamed batches.
@MainActor
enum Translator {
  /// `source` when given, otherwise the dominant language of `text`.
  static func resolveSource(_ source: String?, text: String) throws -> String {
    if let source, !source.isEmpty { return source }
    guard let detected = Detection.dominantLanguage(text) else {
      throw PluginError.unableToIdentifyLanguage()
    }
    return detected
  }

  /// Runs `body` with a session for `source` → `target`.
  ///
  /// - installed: `TranslationSession(installedSource:target:)`, no UI.
  /// - supported: with `downloadIfNeeded`, a hosted `.translationTask`
  ///   session that may show the system download sheet; otherwise
  ///   `notInstalled`.
  /// - unsupported: `unsupportedLanguage`.
  ///
  /// Cancelling the calling task cancels the translation.
  static func withSession(
    source: String, target: String, strategy: String?, downloadIfNeeded: Bool,
    _ body: @escaping @MainActor (TranslationSession) async throws -> Any
  ) async throws -> Any {
    do {
      switch await Availability.status(source: source, target: target, strategy: strategy) {
      case .installed:
        let session = installedSession(source: source, target: target, strategy: strategy)
        return try await withTaskCancellationHandler {
          try await body(session)
        } onCancel: {
          session.cancel()
        }
      case .unsupported:
        throw PluginError.unsupportedLanguage("pairing", source: source, target: target)
      default:
        guard downloadIfNeeded else {
          throw PluginError.notInstalled(source: source, target: target)
        }
        let configuration = makeConfiguration(source: source, target: target, strategy: strategy)
        return try await HostedSession().run(configuration, body)
      }
    } catch {
      throw PluginError.wrap(error, source: source, target: target)
    }
  }

  private static func installedSession(source: String, target: String, strategy: String?)
    -> TranslationSession
  {
    let s = Locale.Language(identifier: source)
    let t = Locale.Language(identifier: target)
    if #available(iOS 26.4, *), let strategy = TranslationSession.Strategy(dartName: strategy) {
      return TranslationSession(installedSource: s, target: t, preferredStrategy: strategy)
    }
    return TranslationSession(installedSource: s, target: t)
  }

  /// `{text, source?, target, strategy?, downloadIfNeeded}` → one response map.
  static func translate(_ args: [String: Any]) async throws -> [String: Any] {
    let text = try args.string("text")
    let target = try args.string("target")
    let source = try resolveSource(args.optionalString("source"), text: text)
    let value = try await withSession(
      source: source, target: target, strategy: args.optionalString("strategy"),
      downloadIfNeeded: args.bool("downloadIfNeeded")
    ) { session in
      try await session.translate(text).dartMap
    }
    return value as? [String: Any] ?? [:]
  }

  /// `{requests: [{text, id}], …}` → response maps, each carrying the
  /// request's `id` as `clientIdentifier` (`translations(from:)`).
  static func translateBatch(_ args: [String: Any]) async throws -> [[String: Any]] {
    let (requests, source, target) = try batchArguments(args)
    let value = try await withSession(
      source: source, target: target, strategy: args.optionalString("strategy"),
      downloadIfNeeded: args.bool("downloadIfNeeded")
    ) { session in
      try await session.translations(from: requests).map(\.dartMap)
    }
    return value as? [[String: Any]] ?? []
  }

  /// Like `translateBatch`, but calls `onResponse` as each response arrives
  /// (`translate(batch:)`).
  static func translateStream(
    _ args: [String: Any], onResponse: @escaping @MainActor ([String: Any]) -> Void
  ) async throws {
    let (requests, source, target) = try batchArguments(args)
    _ = try await withSession(
      source: source, target: target, strategy: args.optionalString("strategy"),
      downloadIfNeeded: args.bool("downloadIfNeeded")
    ) { session in
      for try await response in session.translate(batch: requests) {
        onResponse(response.dartMap)
      }
      return NSNull()
    }
  }

  private static func batchArguments(_ args: [String: Any]) throws
    -> ([TranslationSession.Request], String, String)
  {
    guard let raw = args["requests"] as? [[String: Any]] else {
      throw PluginError.badArguments("Missing list argument 'requests'.")
    }
    let requests = try raw.map {
      TranslationSession.Request(sourceText: try $0.string("text"), clientIdentifier: try $0.string("id"))
    }
    let target = try args.string("target")
    let source = try resolveBatchSource(args.optionalString("source"), texts: requests.map(\.sourceText))
    return (requests, source, target)
  }

  /// `source` when given. Otherwise every text is identified on its own: one
  /// language → that language; two or more → `unableToIdentifyLanguage`
  /// (a session translates from a single language, so the minority texts
  /// would be mistranslated); none → the dominant language of all texts.
  static func resolveBatchSource(_ source: String?, texts: [String]) throws -> String {
    if let source, !source.isEmpty { return source }
    var languages: [String] = []
    for text in texts {
      if let language = Detection.dominantLanguage(text), !languages.contains(language) {
        languages.append(language)
      }
    }
    if languages.count > 1 {
      throw PluginError.unableToIdentifyLanguage(
        "The texts are in more than one language (\(languages.joined(separator: ", "))). "
          + "Pass a source language, or translate each language separately.")
    }
    if let only = languages.first { return only }
    return try resolveSource(nil, text: texts.joined(separator: "\n"))
  }
}

extension TranslationSession.Response {
  var dartMap: [String: Any] {
    [
      "sourceText": sourceText,
      "targetText": targetText,
      "sourceLanguage": sourceLanguage.bcp47,
      "targetLanguage": targetLanguage.bcp47,
      "clientIdentifier": clientIdentifier ?? NSNull(),
    ]
  }
}
