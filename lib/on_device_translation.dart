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
}
