import Flutter
import Foundation
import Translation

/// An error with a code the Dart side maps to a typed exception.
struct PluginError: Error {
  let code: String
  let message: String
  var details: [String: Any]? = nil

  var flutterError: FlutterError {
    FlutterError(code: code, message: message, details: details)
  }

  /// `reason` is `source`, `target` or `pairing`.
  static func unsupportedLanguage(
    _ reason: String, source: String?, target: String?, message: String? = nil
  ) -> PluginError {
    PluginError(
      code: "unsupportedLanguage",
      message: message
        ?? "Translation from \(source ?? "(auto)") to \(target ?? "(auto)") is not supported.",
      details: pairDetails(source, target).merging(["reason": reason]) { a, _ in a })
  }

  static func notInstalled(source: String?, target: String?) -> PluginError {
    PluginError(
      code: "notInstalled",
      message:
        "Translation data for \(source ?? "(auto)") → \(target ?? "(auto)") is not installed. "
        + "Call prepare() or pass downloadIfNeeded: true.",
      details: pairDetails(source, target))
  }

  static func unableToIdentifyLanguage(_ message: String? = nil) -> PluginError {
    PluginError(
      code: "unableToIdentifyLanguage",
      message: message ?? "The source language could not be identified.")
  }

  static func nothingToTranslate() -> PluginError {
    PluginError(code: "nothingToTranslate", message: "There is no text to translate.")
  }

  static func cancelled(_ message: String = "The translation was cancelled.") -> PluginError {
    PluginError(code: "cancelled", message: message)
  }

  static func presentationUnavailable() -> PluginError {
    PluginError(
      code: "presentationUnavailable",
      message: "No visible window to present the translation download sheet from.")
  }

  static func badArguments(_ message: String) -> PluginError {
    PluginError(code: "badArguments", message: message)
  }

  private static func pairDetails(_ source: String?, _ target: String?) -> [String: Any] {
    var d: [String: Any] = [:]
    if let source { d["source"] = source }
    if let target { d["target"] = target }
    return d
  }

  /// Converts any error into a `PluginError`. `TranslationError`s become the
  /// matching typed code; other errors keep their NSError domain/code.
  static func wrap(_ error: Error, source: String? = nil, target: String? = nil) -> PluginError {
    if let e = error as? PluginError { return e }
    if error is CancellationError { return .cancelled() }
    let description = (error as? LocalizedError)?.errorDescription
    if TranslationError.unsupportedSourceLanguage ~= error {
      return .unsupportedLanguage("source", source: source, target: target, message: description)
    }
    if TranslationError.unsupportedTargetLanguage ~= error {
      return .unsupportedLanguage("target", source: source, target: target, message: description)
    }
    if TranslationError.unsupportedLanguagePairing ~= error {
      return .unsupportedLanguage("pairing", source: source, target: target, message: description)
    }
    if TranslationError.unableToIdentifyLanguage ~= error {
      return .unableToIdentifyLanguage(description)
    }
    if TranslationError.nothingToTranslate ~= error { return .nothingToTranslate() }
    if TranslationError.alreadyCancelled ~= error { return .cancelled(description ?? "The translation was cancelled.") }
    if TranslationError.notInstalled ~= error { return .notInstalled(source: source, target: target) }
    let ns = error as NSError
    return PluginError(
      code: "translationFailed", message: description ?? ns.localizedDescription,
      details: ["domain": ns.domain, "code": ns.code])
  }
}

extension Dictionary where Key == String, Value == Any {
  func string(_ key: String) throws -> String {
    guard let v = self[key] as? String else {
      throw PluginError.badArguments("Missing string argument '\(key)'.")
    }
    return v
  }

  func optionalString(_ key: String) -> String? { self[key] as? String }

  func int(_ key: String) throws -> Int {
    guard let v = self[key] as? Int else {
      throw PluginError.badArguments("Missing int argument '\(key)'.")
    }
    return v
  }

  func bool(_ key: String) -> Bool { self[key] as? Bool ?? false }
}

extension Locale.Language {
  /// BCP-47 form for Dart, e.g. `en-US`, `zh-Hans-CN`, `ja`.
  var bcp47: String { Locale(languageComponents: .init(language: self)).identifier(.bcp47) }
}

@available(iOS 26.4, *)
extension TranslationSession.Strategy {
  /// `highFidelity` / `lowLatency` from Dart; `nil` keeps the system default.
  init?(dartName: String?) {
    switch dartName {
    case "highFidelity": self = .highFidelity
    case "lowLatency": self = .lowLatency
    default: return nil
    }
  }
}

/// A `.translationTask` configuration honouring the preferred strategy on
/// iOS 26.4+ (ignored on earlier versions).
func makeConfiguration(source: String?, target: String?, strategy: String?)
  -> TranslationSession.Configuration
{
  let s = source.map(Locale.Language.init(identifier:))
  let t = target.map(Locale.Language.init(identifier:))
  if #available(iOS 26.4, *), let strategy = TranslationSession.Strategy(dartName: strategy) {
    return .init(source: s, target: t, preferredStrategy: strategy)
  }
  return .init(source: s, target: t)
}
