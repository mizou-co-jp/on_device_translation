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
        await platform.languageStatus('en', 'ja', null),
        LanguageStatus.supported,
      );
      expect(calls.last.arguments, {
        'source': 'en',
        'target': 'ja',
        'strategy': null,
      });
      expect(
        await platform.languageStatusForText('Hello', 'ja', null),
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
        platform.languageStatusForText('??', 'ja', null),
        throwsA(isA<LanguageDetectionFailedException>()),
      );
    });
  });

  group('downloads', () {
    test(
      'prepare passes the pair and strategy and decodes the status',
      () async {
        handle((call) async => 'installed');
        expect(
          await platform.prepare('en', 'ja', TranslationStrategy.lowLatency),
          LanguageStatus.installed,
        );
        expect(calls.single.method, 'prepare');
        expect(calls.single.arguments, {
          'source': 'en',
          'target': 'ja',
          'strategy': 'lowLatency',
        });
      },
    );

    test('unsupported pairs become UnsupportedLanguageException', () async {
      handle(
        (call) async => throw PlatformException(
          code: 'unsupportedLanguage',
          message: 'no',
          details: {'reason': 'pairing', 'source': 'en', 'target': 'xx'},
        ),
      );
      await expectLater(
        platform.prepare('en', 'xx', null),
        throwsA(
          isA<UnsupportedLanguageException>()
              .having(
                (e) => e.reason,
                'reason',
                UnsupportedLanguageReason.pairing,
              )
              .having((e) => e.target, 'target', 'xx'),
        ),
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
