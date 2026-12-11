/// Whether a language pair can be translated on this device
/// (`LanguageAvailability.Status`).
enum LanguageStatus {
  /// The pair is supported and its data is on the device; translation works
  /// offline right away.
  installed,

  /// The pair is supported but its data must be downloaded first
  /// (see `OnDeviceTranslation.prepare`).
  supported,

  /// The pair cannot be translated.
  unsupported;

  /// Whether the pair can be translated at all (installed or downloadable).
  bool get isSupported => this != unsupported;
}

/// Which translation model the system should prefer
/// (`TranslationSession.Strategy`, iOS 26.4+).
///
/// On iOS 26.0–26.3 the value is ignored and the system default is used.
enum TranslationStrategy {
  /// Higher quality, slower; may use a larger model.
  highFidelity,

  /// Faster, lighter translations.
  lowLatency,
}

/// One text in a batch translation (`TranslationSession.Request`).
class TranslationRequest {
  /// Creates a request for [text]. [id] is returned unchanged on the
  /// matching [TranslationResult], so results can be matched to requests.
  const TranslationRequest(this.text, {this.id});

  /// The text to translate.
  final String text;

  /// Your identifier for this request (any string; `null` is fine).
  final String? id;

  @override
  String toString() => 'TranslationRequest(${id ?? '-'}: $text)';
}

/// The translation of one text (`TranslationSession.Response`).
class TranslationResult {
  /// Creates a result. Normally produced by the plugin.
  const TranslationResult({
    required this.sourceText,
    required this.targetText,
    required this.sourceLanguage,
    required this.targetLanguage,
    this.id,
  });

  /// The original text.
  final String sourceText;

  /// The translated text.
  final String targetText;

  /// BCP-47 identifier of the language translated from.
  final String sourceLanguage;

  /// BCP-47 identifier of the language translated to.
  final String targetLanguage;

  /// The [TranslationRequest.id] of the request, for batch translations.
  final String? id;

  /// Decodes the native map. [id] replaces the native client identifier.
  factory TranslationResult.fromMap(Map<Object?, Object?> map, {String? id}) =>
      TranslationResult(
        sourceText: map['sourceText'] as String,
        targetText: map['targetText'] as String,
        sourceLanguage: map['sourceLanguage'] as String,
        targetLanguage: map['targetLanguage'] as String,
        id: id,
      );

  @override
  String toString() =>
      'TranslationResult($sourceLanguage→$targetLanguage: $targetText)';
}

/// Options shared by the translate calls. Used by platform implementations.
class TranslationOptions {
  /// Creates options. A `null` [source] is identified from the text.
  const TranslationOptions({
    required this.target,
    this.source,
    this.downloadIfNeeded = false,
    this.strategy,
  });

  /// Source language, or `null` to identify it from the text.
  final String? source;

  /// Target language.
  final String target;

  /// Whether the system download sheet may be shown when the pair is
  /// supported but not installed.
  final bool downloadIfNeeded;

  /// Preferred model (iOS 26.4+).
  final TranslationStrategy? strategy;

  /// The channel arguments.
  Map<String, Object?> toMap() => {
    'source': source,
    'target': target,
    'downloadIfNeeded': downloadIfNeeded,
    'strategy': strategy?.name,
  };
}

/// One possible language of a text, with its probability.
class LanguageCandidate {
  /// Creates a candidate.
  const LanguageCandidate(this.language, this.confidence);

  /// BCP-47 identifier (`en`, `ja`, `zh-Hans`, …).
  final String language;

  /// Probability between 0 and 1.
  final double confidence;

  @override
  String toString() =>
      'LanguageCandidate($language, ${confidence.toStringAsFixed(3)})';
}

/// The result of `OnDeviceTranslation.detectLanguage`
/// (`NLLanguageRecognizer`).
class LanguageDetection {
  /// Creates a result. Normally produced by the plugin.
  const LanguageDetection({required this.language, required this.candidates});

  /// The most likely language, or `null` when it could not be determined.
  final String? language;

  /// The most likely languages, highest confidence first.
  final List<LanguageCandidate> candidates;

  /// Decodes the native map.
  factory LanguageDetection.fromMap(Map<Object?, Object?> map) =>
      LanguageDetection(
        language: map['dominantLanguage'] as String?,
        candidates: List.unmodifiable([
          for (final c
              in (map['candidates'] as List).cast<Map<Object?, Object?>>())
            LanguageCandidate(
              c['language'] as String,
              (c['confidence'] as num).toDouble(),
            ),
        ]),
      );

  @override
  String toString() => 'LanguageDetection($language, $candidates)';
}
