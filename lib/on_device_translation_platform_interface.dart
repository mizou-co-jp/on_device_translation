import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'on_device_translation_method_channel.dart';
import 'src/models.dart';

/// The interface that platform implementations of `on_device_translation`
/// extend.
///
/// Apps should use `OnDeviceTranslation` instead. This class is public so
/// tests can replace [instance] with a fake.
abstract class OnDeviceTranslationPlatform extends PlatformInterface {
  /// Constructs an OnDeviceTranslationPlatform.
  OnDeviceTranslationPlatform() : super(token: _token);

  static final Object _token = Object();

  static OnDeviceTranslationPlatform _instance =
      MethodChannelOnDeviceTranslation();

  /// The default instance of [OnDeviceTranslationPlatform] to use.
  ///
  /// Defaults to [MethodChannelOnDeviceTranslation].
  static OnDeviceTranslationPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [OnDeviceTranslationPlatform] when
  /// they register themselves.
  static set instance(OnDeviceTranslationPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// See `OnDeviceTranslation.supportedLanguages`.
  Future<List<String>> supportedLanguages() => throw UnimplementedError(
    'supportedLanguages() has not been implemented.',
  );

  /// See `OnDeviceTranslation.languageStatus`.
  Future<LanguageStatus> languageStatus(
    String source,
    String target,
    TranslationStrategy? strategy,
  ) => throw UnimplementedError('languageStatus() has not been implemented.');

  /// See `OnDeviceTranslation.languageStatusForText`.
  Future<LanguageStatus> languageStatusForText(
    String text,
    String target,
    TranslationStrategy? strategy,
  ) => throw UnimplementedError(
    'languageStatusForText() has not been implemented.',
  );

  /// See `OnDeviceTranslation.prepare`.
  Future<LanguageStatus> prepare(
    String source,
    String target,
    TranslationStrategy? strategy,
  ) => throw UnimplementedError('prepare() has not been implemented.');

  /// See `OnDeviceTranslation.translate`.
  Future<TranslationResult> translate(
    String text,
    TranslationOptions options,
  ) => throw UnimplementedError('translate() has not been implemented.');

  /// See `OnDeviceTranslation.translateBatch`.
  Future<List<TranslationResult>> translateBatch(
    List<TranslationRequest> requests,
    TranslationOptions options,
  ) => throw UnimplementedError('translateBatch() has not been implemented.');

  /// See `OnDeviceTranslation.translateStream`.
  Stream<TranslationResult> translateStream(
    List<TranslationRequest> requests,
    TranslationOptions options,
  ) => throw UnimplementedError('translateStream() has not been implemented.');

  /// See `OnDeviceTranslation.detectLanguage`.
  Future<LanguageDetection> detectLanguage(
    String text, {
    required int maxCandidates,
    Map<String, double>? hints,
    List<String>? constraints,
  }) => throw UnimplementedError('detectLanguage() has not been implemented.');
}
