# on_device_translation

Translate text and identify languages **on the device** in Flutter apps, using
Apple's [Translation](https://developer.apple.com/documentation/translation)
framework and `NLLanguageRecognizer` (iOS 26+). Text never leaves the device,
and there are no API keys.

<p align="center">
  <img src="https://raw.githubusercontent.com/mizou-co-jp/on_device_translation/main/doc/images/example_home.png" alt="The example app: language pickers, language status, and buttons for translate, batch, stream and language detection" width="300">
</p>

*The bundled `example/` app, running in the iOS Simulator.*

- Language support: supported languages, and whether a pair is
  `installed`, `supported` (downloadable) or `unsupported`
- Language data downloads, with the system download sheet
- Single, batch and streamed translation
- Language identification with confidence scores
- Typed exceptions

No network calls by the plugin (the system downloads language data once,
with the user's consent).

## Quick start

1. Add the package and set your app's minimum iOS version to 26.0
   (`platform :ios, '26.0'` in `ios/Podfile`, and `IPHONEOS_DEPLOYMENT_TARGET`
   in Xcode):

   ```sh
   flutter pub add on_device_translation
   ```

2. Translate:

   ```dart
   import 'package:on_device_translation/on_device_translation.dart';

   Future<void> main() async {
     const translator = OnDeviceTranslation();

     // Download the language pair if needed (shows the system sheet).
     await translator.prepare(source: 'en', target: 'ja');

     final result = await translator.translate(
       'Good morning.',
       source: 'en',
       target: 'ja',
     );
     print(result.targetText);
   }
   ```

   Call it from a running app (it needs a foreground window for the download
   sheet), for example from a button handler.

## Platform support

| Platform | Support |
| --- | --- |
| iOS 26.0+ | Yes |
| iOS 26.4+ | Yes, plus `TranslationStrategy` (`highFidelity` / `lowLatency`) |
| Android, macOS, web, Windows, Linux | No — every call throws `UnsupportedPlatformException`. Check `OnDeviceTranslation.isSupportedPlatform`. |

Set the minimum iOS version of your app to 26.0
(`ios/Podfile`: `platform :ios, '26.0'`, and `IPHONEOS_DEPLOYMENT_TARGET` in
Xcode). Both Swift Package Manager and CocoaPods are supported.

No `Info.plist` keys or permissions are needed.

## More examples

```dart
import 'package:on_device_translation/on_device_translation.dart';

const translator = OnDeviceTranslation();

// Is the pair ready?
final status = await translator.languageStatus(source: 'en', target: 'ja');
// LanguageStatus.installed / supported / unsupported

// Download it (shows the system sheet when needed).
if (status == LanguageStatus.supported) {
  await translator.prepare(source: 'en', target: 'ja');
}

// Translate one text.
final result = await translator.translate('Good morning.', source: 'en', target: 'ja');
print(result.targetText);

// Leave `source` out to identify it automatically.
await translator.translate('Bonjour', target: 'en');

// Translate many texts; results come back in request order with your ids.
// All texts must share one language (a mixed batch without `source` throws).
final results = await translator.translateBatch([
  const TranslationRequest('Hello', id: 'greeting'),
  const TranslationRequest('Goodbye', id: 'farewell'),
], source: 'en', target: 'de');

// Or receive each result as soon as it is ready (any order).
translator
    .translateStream([const TranslationRequest('Hello', id: 'greeting')], source: 'en', target: 'de')
    .listen((r) => print('${r.id}: ${r.targetText}'));

// Identify the language.
final d = await translator.detectLanguage('こんにちは', maxCandidates: 3);
print(d.language);             // ja
print(d.candidates.first.confidence);
```

Languages are BCP-47 identifiers as returned by `supportedLanguages()`
(`en`, `ja`, `zh-Hans`, `pt-BR`, …).

## How downloads work

Apple only lets a `TranslationSession` created by SwiftUI's
`.translationTask` modifier show the language download sheet; a session made
with `TranslationSession(installedSource:target:)` (no UI) can only use
languages that are already installed. The plugin uses both:

| Pair status | `downloadIfNeeded: false` (default) | `downloadIfNeeded: true` / `prepare()` |
| --- | --- | --- |
| `installed` | Translates with a UI-less session. | Same — no UI is shown. |
| `supported` | Throws `LanguageNotInstalledException`. | Shows the system download sheet, then translates. |
| `unsupported` | Throws `UnsupportedLanguageException`. | Same. |

For the sheet, the plugin briefly adds an invisible 1×1 pt, non-interactive
`UIHostingController` as a child of your app's top-most view controller,
runs the work inside its `.translationTask`, and removes it when done. You
don't need any SwiftUI code. Notes:

- The app must be in the foreground with a visible window, otherwise
  `PresentationUnavailableException` is thrown.
- `prepare()` returns `installed` when the download finished, or `supported`
  when the user declined (or the download continues in the background).
- `prepare()` does not throw when the user dismisses the sheet; it returns
  the pair's status. A translate call whose sheet is dismissed may throw
  `TranslationCancelledException` or `LanguageNotInstalledException`.
- Calls that need the sheet run one at a time, in call order.
- Users can also manage languages in Settings › Apps › Translate.

## Errors

Every error is a subclass of the sealed `TranslationException`:

| Exception | When |
| --- | --- |
| `UnsupportedPlatformException` | Not running on iOS. |
| `UnsupportedLanguageException` | The source, target or pair is not supported (`reason`). |
| `LanguageNotInstalledException` | The pair is supported but not downloaded and `downloadIfNeeded` is false. |
| `LanguageDetectionFailedException` | `source` was omitted and the language could not be identified, or the texts of a batch/stream are in more than one language. |
| `NothingToTranslateException` | The text is empty. |
| `TranslationCancelledException` | The request was cancelled (stream cancelled, sheet dismissed). |
| `PresentationUnavailableException` | The download sheet could not be shown (no foreground window). |
| `TranslationFailedException` | Any other system error (`nativeDomain`, `nativeCode`). |

```dart
try {
  await translator.translate(text, target: 'ja');
} on LanguageNotInstalledException {
  // offer a download
} on TranslationException catch (e) {
  print(e.code);
}
```

## Translation strategy (iOS 26.4+)

`languageStatus`, `prepare` and the translate calls accept
`strategy: TranslationStrategy.highFidelity` or `.lowLatency`. On iOS 26.0–26.3
the value is ignored.

## Example

`example/` lets you pick languages, check and download the pair, translate
(single, per line in a batch, or streamed) and see language identification
candidates.

## License

MIT
