import 'dart:async';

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

  group('translation', () {
    Map<String, Object?> response(String id, String text) => {
      'sourceText': text,
      'targetText': '[$text]',
      'sourceLanguage': 'en',
      'targetLanguage': 'ja',
      'clientIdentifier': id,
    };

    test('translate sends the options and decodes the result', () async {
      handle(
        (call) async => response('x', 'Hello')..remove('clientIdentifier'),
      );
      final r = await platform.translate(
        'Hello',
        const TranslationOptions(target: 'ja', downloadIfNeeded: true),
      );
      expect(r.targetText, '[Hello]');
      expect(r.sourceLanguage, 'en');
      expect(calls.single.arguments, {
        'source': null,
        'target': 'ja',
        'downloadIfNeeded': true,
        'strategy': null,
        'text': 'Hello',
      });
    });

    test('batch results follow request order and keep user ids', () async {
      // Native answers out of order.
      handle((call) async => [response('1', 'b'), response('0', 'a')]);
      final results = await platform.translateBatch(const [
        TranslationRequest('a', id: 'first'),
        TranslationRequest('b'),
      ], const TranslationOptions(target: 'ja'));
      expect(results.map((r) => r.targetText), ['[a]', '[b]']);
      expect(results.map((r) => r.id), ['first', null]);
      expect((calls.single.arguments as Map)['requests'], [
        {'text': 'a', 'id': '0'},
        {'text': 'b', 'id': '1'},
      ]);
    });

    test('stream delivers data events and closes on done', () async {
      handle((call) async => null);
      final stream = platform.translateStream(const [
        TranslationRequest('a', id: 'A'),
      ], const TranslationOptions(target: 'ja'));
      final results = <TranslationResult>[];
      final done = stream.listen(results.add).asFuture<void>();
      await pumpEventQueue();
      final id = (calls.single.arguments as Map)['id'];
      emit({'id': id, 'event': 'data', 'data': response('0', 'a')});
      emit({'id': id, 'event': 'done'});
      await done;
      expect(results.single.id, 'A');
      expect(calls.single.method, 'startStream');
    });

    test('cancelling after the first result sends cancelStream', () async {
      handle((call) async => null);
      final results = <TranslationResult>[];
      late StreamSubscription<TranslationResult> sub;
      sub = platform
          .translateStream(const [
            TranslationRequest('a'),
            TranslationRequest('b'),
          ], const TranslationOptions(target: 'ja'))
          .listen((r) {
            results.add(r);
            sub.cancel();
          });
      await pumpEventQueue();
      final id = (calls.single.arguments as Map)['id'];
      emit({'id': id, 'event': 'data', 'data': response('0', 'a')});
      emit({'id': id, 'event': 'data', 'data': response('1', 'b')});
      await pumpEventQueue();
      expect(results.map((r) => r.targetText), ['[a]']);
      expect(calls.map((c) => c.method), ['startStream', 'cancelStream']);
      expect(calls.last.arguments, {'id': id});
    });

    test('a malformed event fails and closes the stream', () async {
      handle((call) async => null);
      final errors = <Object>[];
      final closed = Completer<void>();
      platform
          .translateStream(const [
            TranslationRequest('a'),
          ], const TranslationOptions(target: 'ja'))
          .listen(null, onError: errors.add, onDone: closed.complete);
      await pumpEventQueue();
      final id = (calls.single.arguments as Map)['id'];
      emit({'id': id, 'event': 'data', 'data': 'not a map'});
      await closed.future;
      expect(errors, hasLength(1));
      expect(calls.last.method, 'cancelStream');
    });
  });

  test('detectLanguage sends options and decodes candidates', () async {
    handle(
      (call) async => {
        'dominantLanguage': 'ja',
        'candidates': [
          {'language': 'ja', 'confidence': 0.9},
          {'language': 'zh-Hans', 'confidence': 0.1},
        ],
      },
    );
    final d = await platform.detectLanguage(
      'こんにちは',
      maxCandidates: 2,
      hints: {'ja': 0.5},
    );
    expect(d.language, 'ja');
    expect(d.candidates.map((c) => c.language), ['ja', 'zh-Hans']);
    expect(d.candidates.first.confidence, 0.9);
    expect(calls.single.arguments, {
      'text': 'こんにちは',
      'maxCandidates': 2,
      'hints': {'ja': 0.5},
      'constraints': null,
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
