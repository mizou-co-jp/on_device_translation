import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:on_device_translation/on_device_translation.dart';
import 'package:on_device_translation/on_device_translation_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platform = MethodChannelOnDeviceTranslation();
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void handle(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(platform.methodChannel, (call) {
      calls.add(call);
      return handler(call);
    });
  }

  // Native events are delivered straight to the channel: the plugin keeps a
  // single subscription for its lifetime, so a per-test mock stream handler
  // would only ever see the first `listen`.
  // ignore: unused_element
  void emit(Map<String, Object?> event) {
    messenger.handlePlatformMessage(
      platform.eventChannel.name,
      const StandardMethodCodec().encodeSuccessEnvelope(event),
      (_) {},
    );
  }

  setUp(() {
    calls.clear();
    messenger.setMockStreamHandler(
      platform.eventChannel,
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  });
  tearDown(
    () => messenger.setMockMethodCallHandler(platform.methodChannel, null),
  );

  group('availability', () {
    test('decodes languages and pair status', () async {
      handle(
        (call) async => switch (call.method) {
          'supportedLanguages' => ['en-US', 'ja-JP'],
          'languageStatus' => 'supported',
          'languageStatusForText' => 'installed',
          _ => null,
        },
      );

      expect(await platform.supportedLanguages(), ['en-US', 'ja-JP']);
      expect(
        await platform.languageStatus('en', 'ja'),
        LanguageStatus.supported,
      );
      expect(calls.last.arguments, {'source': 'en', 'target': 'ja'});
      expect(
        await platform.languageStatusForText('Hello', 'ja'),
        LanguageStatus.installed,
      );
    });

    test('maps native errors to typed exceptions', () async {
      handle(
        (call) async => throw PlatformException(
          code: 'unableToIdentifyLanguage',
          message: 'nope',
        ),
      );
      await expectLater(
        platform.languageStatusForText('??', 'ja'),
        throwsA(isA<LanguageDetectionFailedException>()),
      );
    });
  });

  test('throws UnsupportedPlatformException off iOS', () {
    // flutter_test reports Android as the default target platform.
    expect(
      () => const OnDeviceTranslation().supportedLanguages(),
      throwsA(isA<UnsupportedPlatformException>()),
    );
  });
}
