import 'package:flutter/services.dart';

/// Base class for every error thrown by this plugin.
///
/// Errors are `sealed`, so a `switch` over them is checked for exhaustiveness:
///
/// ```dart
/// try {
///   await translator.translate('Hello', target: 'ja');
/// } on TranslationException catch (e) {
///   switch (e) {
///     case UnsupportedPlatformException():
///     case UnsupportedLanguageException():
///     case LanguageNotInstalledException():
///     case LanguageDetectionFailedException():
///     case NothingToTranslateException():
///     case TranslationCancelledException():
///     case PresentationUnavailableException():
///     case TranslationFailedException():
///   }
/// }
/// ```
sealed class TranslationException implements Exception {
  const TranslationException(this.message);

  /// Human readable description, usually the native error message.
  final String message;

  /// The machine readable code used on the platform channel.
  String get code;

  /// Converts a [PlatformException] raised by the native side into the
  /// matching typed exception. Unknown codes become
  /// [TranslationFailedException].
  factory TranslationException.fromPlatformException(PlatformException e) {
    final details = e.details is Map ? e.details as Map : const {};
    final message = e.message ?? e.code;
    final source = details['source'] as String?;
    final target = details['target'] as String?;
    switch (e.code) {
      case UnsupportedPlatformException.errorCode:
        return UnsupportedPlatformException(message);
      case UnsupportedLanguageException.errorCode:
        return UnsupportedLanguageException(
          message,
          reason: UnsupportedLanguageReason.values.byName(
            details['reason'] as String? ?? 'pairing',
          ),
          source: source,
          target: target,
        );
      case LanguageNotInstalledException.errorCode:
        return LanguageNotInstalledException(
          message,
          source: source,
          target: target,
        );
      case LanguageDetectionFailedException.errorCode:
        return LanguageDetectionFailedException(message);
      case NothingToTranslateException.errorCode:
        return NothingToTranslateException(message);
      case TranslationCancelledException.errorCode:
        return TranslationCancelledException(message);
      case PresentationUnavailableException.errorCode:
        return PresentationUnavailableException(message);
      default:
        return TranslationFailedException(
          message,
          nativeDomain: details['domain'] as String?,
          nativeCode: details['code'] as int?,
        );
    }
  }

  @override
  String toString() => '$runtimeType($code): $message';
}

/// The plugin was called on a platform other than iOS (Android, web,
/// desktop). Apple's Translation framework only exists on Apple platforms.
final class UnsupportedPlatformException extends TranslationException {
  /// Creates a [UnsupportedPlatformException].
  const UnsupportedPlatformException(super.message);

  /// Error code used on the platform channel.
  static const errorCode = 'unsupportedPlatform';

  @override
  String get code => errorCode;
}

/// Which side of a translation an [UnsupportedLanguageException] refers to.
enum UnsupportedLanguageReason {
  /// The source language cannot be translated from
  /// (`TranslationError.unsupportedSourceLanguage`).
  source,

  /// The target language cannot be translated to
  /// (`TranslationError.unsupportedTargetLanguage`).
  target,

  /// Both languages are supported, but not as this pair
  /// (`TranslationError.unsupportedLanguagePairing`, or `LanguageAvailability`
  /// returned `unsupported`).
  pairing,
}

/// The language or language pair cannot be translated on this device.
final class UnsupportedLanguageException extends TranslationException {
  /// Creates a [UnsupportedLanguageException].
  const UnsupportedLanguageException(
    super.message, {
    required this.reason,
    this.source,
    this.target,
  });

  /// Error code used on the platform channel.
  static const errorCode = 'unsupportedLanguage';

  /// Which language was rejected.
  final UnsupportedLanguageReason reason;

  /// The source language identifier, when known.
  final String? source;

  /// The target language identifier, when known.
  final String? target;

  @override
  String get code => errorCode;
}

/// The language pair is supported but its data is not downloaded yet, and
/// the call was not allowed to ask the user to download it.
///
/// Call `OnDeviceTranslation.prepare`, or pass `downloadIfNeeded: true`.
final class LanguageNotInstalledException extends TranslationException {
  /// Creates a [LanguageNotInstalledException].
  const LanguageNotInstalledException(
    super.message, {
    this.source,
    this.target,
  });

  /// Error code used on the platform channel.
  static const errorCode = 'notInstalled';

  /// The source language identifier, when known.
  final String? source;

  /// The target language identifier, when known.
  final String? target;

  @override
  String get code => errorCode;
}

/// No source language was given and it could not be identified from the
/// text (`TranslationError.unableToIdentifyLanguage`).
final class LanguageDetectionFailedException extends TranslationException {
  /// Creates a [LanguageDetectionFailedException].
  const LanguageDetectionFailedException(super.message);

  /// Error code used on the platform channel.
  static const errorCode = 'unableToIdentifyLanguage';

  @override
  String get code => errorCode;
}

/// The text (or every text in a batch) was empty
/// (`TranslationError.nothingToTranslate`).
final class NothingToTranslateException extends TranslationException {
  /// Creates a [NothingToTranslateException].
  const NothingToTranslateException(super.message);

  /// Error code used on the platform channel.
  static const errorCode = 'nothingToTranslate';

  @override
  String get code => errorCode;
}

/// The translation was cancelled, for example because the user dismissed
/// the system download sheet (`TranslationError.alreadyCancelled` or a Swift
/// `CancellationError`).
final class TranslationCancelledException extends TranslationException {
  /// Creates a [TranslationCancelledException].
  const TranslationCancelledException(super.message);

  /// Error code used on the platform channel.
  static const errorCode = 'cancelled';

  @override
  String get code => errorCode;
}

/// The system download sheet had to be shown, but the app has no visible
/// window (for example it is in the background).
final class PresentationUnavailableException extends TranslationException {
  /// Creates a [PresentationUnavailableException].
  const PresentationUnavailableException(super.message);

  /// Error code used on the platform channel.
  static const errorCode = 'presentationUnavailable';

  @override
  String get code => errorCode;
}

/// Any other failure reported by the Translation framework.
final class TranslationFailedException extends TranslationException {
  /// Creates a [TranslationFailedException].
  const TranslationFailedException(
    super.message, {
    this.nativeDomain,
    this.nativeCode,
  });

  /// Error code used on the platform channel.
  static const errorCode = 'translationFailed';

  /// The `NSError` domain of the native error.
  final String? nativeDomain;

  /// The `NSError` code of the native error.
  final int? nativeCode;

  @override
  String get code => errorCode;
}
