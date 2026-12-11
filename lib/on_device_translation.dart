/// Flutter bindings for Apple's on-device `Translation` framework and the
/// `NaturalLanguage` language recognizer (iOS 26 and later).
library;

import 'package:flutter/foundation.dart';

import 'on_device_translation_platform_interface.dart';
import 'src/exceptions.dart';
import 'src/models.dart';

export 'src/exceptions.dart';
export 'src/models.dart';

/// Entry point of the plugin.
///
/// All methods throw a subclass of [TranslationException] on failure;
/// streams deliver the same exceptions as stream errors. On any platform
/// other than iOS every method throws [UnsupportedPlatformException].
///
/// Languages are identified by BCP-47 strings such as `en`, `en-US`, `ja`
/// or `zh-Hans`.
class OnDeviceTranslation {
  /// Creates a handle. Instances are lightweight and share native state.
  const OnDeviceTranslation();

  /// Whether the plugin can run on the current platform (iOS only).
  ///
  /// The plugin requires iOS 26, so on iOS this is always `true`.
  static bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  OnDeviceTranslationPlatform get _platform {
    if (!isSupportedPlatform) {
      throw UnsupportedPlatformException(
        'on_device_translation only supports iOS '
        '(current platform: ${kIsWeb ? 'web' : defaultTargetPlatform.name}).',
      );
    }
    return OnDeviceTranslationPlatform.instance;
  }

  // ---------------------------------------------------------------------------
  // Availability (LanguageAvailability)
  // ---------------------------------------------------------------------------

  /// BCP-47 identifiers of every language the Translation framework supports
  /// (`LanguageAvailability.supportedLanguages`), e.g. `en-US`, `ja-JP`,
  /// `zh-Hans-CN`. Whether a language is downloaded is a property of a pair;
  /// use [languageStatus] for that.
  Future<List<String>> supportedLanguages() => _platform.supportedLanguages();

  /// Whether text in [source] can be translated into [target]
  /// (`LanguageAvailability.status(from:to:)`).
  ///
  /// [LanguageStatus.installed] means the pair works offline now,
  /// [LanguageStatus.supported] means its data must be downloaded first with
  /// [prepare] (or `downloadIfNeeded: true`).
  ///
  /// [strategy] selects the model to check on iOS 26.4+
  /// (`LanguageAvailability(preferredStrategy:)`).
  Future<LanguageStatus> languageStatus({
    required String source,
    required String target,
    TranslationStrategy? strategy,
  }) => _platform.languageStatus(source, target, strategy);

  /// Like [languageStatus], but the source language is identified from
  /// [text] (`LanguageAvailability.status(for:to:)`).
  ///
  /// Throws [LanguageDetectionFailedException] when the language of [text]
  /// cannot be identified.
  Future<LanguageStatus> languageStatusForText(
    String text, {
    required String target,
    TranslationStrategy? strategy,
  }) => _platform.languageStatusForText(text, target, strategy);

  // ---------------------------------------------------------------------------
  // Downloads
  // ---------------------------------------------------------------------------

  /// Makes sure the data for [source] → [target] is on the device
  /// (`TranslationSession.prepareTranslation()`), and returns the pair's
  /// status afterwards.
  ///
  /// - Already [LanguageStatus.installed]: returns immediately, no UI.
  /// - [LanguageStatus.supported]: the system shows its download sheet over
  ///   your app and the future completes when the user has answered. Returns
  ///   [LanguageStatus.installed] when the download finished, or
  ///   [LanguageStatus.supported] when the user declined (or the download is
  ///   still running in the background).
  /// - [LanguageStatus.unsupported]: throws [UnsupportedLanguageException].
  ///
  /// The sheet can only be presented while the app is in the foreground;
  /// otherwise this throws [PresentationUnavailableException]. Dismissing
  /// the sheet is treated as declining: no exception, the status is returned.
  Future<LanguageStatus> prepare({
    required String source,
    required String target,
    TranslationStrategy? strategy,
  }) => _platform.prepare(source, target, strategy);

  // ---------------------------------------------------------------------------
  // Translation (TranslationSession)
  // ---------------------------------------------------------------------------

  /// Translates [text] into [target].
  ///
  /// [source] is the language of [text]; leave it `null` to identify it with
  /// `NLLanguageRecognizer` (throws [LanguageDetectionFailedException] when
  /// that fails).
  ///
  /// When the pair is installed, the translation runs without any UI
  /// (`TranslationSession(installedSource:target:)`). When it is supported
  /// but not downloaded, this throws [LanguageNotInstalledException] unless
  /// [downloadIfNeeded] is `true`, in which case the system download sheet is
  /// shown first (see [prepare]). Unsupported pairs throw
  /// [UnsupportedLanguageException].
  Future<TranslationResult> translate(
    String text, {
    String? source,
    required String target,
    bool downloadIfNeeded = false,
    TranslationStrategy? strategy,
  }) => _platform.translate(
    text,
    TranslationOptions(
      source: source,
      target: target,
      downloadIfNeeded: downloadIfNeeded,
      strategy: strategy,
    ),
  );

  /// Translates several texts in one session
  /// (`TranslationSession.translations(from:)`) and returns the results in
  /// the order of [requests]. Each result carries its request's
  /// [TranslationRequest.id].
  ///
  /// All texts must be in the same language. When [source] is `null`, each
  /// text is identified on its own; if they turn out to be in two or more
  /// languages this throws [LanguageDetectionFailedException] (translate each
  /// language separately, or pass [source]). Other parameters behave as in
  /// [translate].
  Future<List<TranslationResult>> translateBatch(
    List<TranslationRequest> requests, {
    String? source,
    required String target,
    bool downloadIfNeeded = false,
    TranslationStrategy? strategy,
  }) => _platform.translateBatch(
    requests,
    TranslationOptions(
      source: source,
      target: target,
      downloadIfNeeded: downloadIfNeeded,
      strategy: strategy,
    ),
  );

  /// Like [translateBatch], but delivers each result as soon as it is ready
  /// (`TranslationSession.translate(batch:)`). Results may arrive in any
  /// order; match them with [TranslationResult.id].
  /// A [source] left `null` is resolved as in [translateBatch].
  ///
  /// Cancelling the subscription cancels the remaining translations.
  Stream<TranslationResult> translateStream(
    List<TranslationRequest> requests, {
    String? source,
    required String target,
    bool downloadIfNeeded = false,
    TranslationStrategy? strategy,
  }) => _platform.translateStream(
    requests,
    TranslationOptions(
      source: source,
      target: target,
      downloadIfNeeded: downloadIfNeeded,
      strategy: strategy,
    ),
  );

  // ---------------------------------------------------------------------------
  // Language identification (NLLanguageRecognizer)
  // ---------------------------------------------------------------------------

  /// Identifies the language of [text] on the device.
  ///
  /// Returns the dominant language (`null` when undetermined) and up to
  /// [maxCandidates] candidates with their probabilities, highest first.
  ///
  /// [hints] maps BCP-47 codes to prior weights (e.g. `{'ja': 0.8}`) and
  /// [constraints] limits the result to the given languages. Empty or
  /// whitespace-only text throws [NothingToTranslateException].
  ///
  /// Identified codes can be passed directly to [translate] as `source`,
  /// but check them with [languageStatus] first: the recognizer knows more
  /// languages than Translation supports.
  Future<LanguageDetection> detectLanguage(
    String text, {
    int maxCandidates = 3,
    Map<String, double>? hints,
    List<String>? constraints,
  }) {
    RangeError.checkValueInInterval(maxCandidates, 1, 100, 'maxCandidates');
    return _platform.detectLanguage(
      text,
      maxCandidates: maxCandidates,
      hints: hints,
      constraints: constraints,
    );
  }
}
