import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'on_device_translation_platform_interface.dart';
import 'src/exceptions.dart';
import 'src/models.dart';

/// An implementation of [OnDeviceTranslationPlatform] that uses a method
/// channel for calls and a single event channel for streams.
///
/// Every stream gets an integer id. Native events carry that id, so several
/// streams can run at the same time over one event channel.
class MethodChannelOnDeviceTranslation extends OnDeviceTranslationPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel(
    'jp.co.mizou/on_device_translation',
  );

  /// The event channel that carries streamed translation results.
  @visibleForTesting
  final eventChannel = const EventChannel(
    'jp.co.mizou/on_device_translation/events',
  );

  Stream<Map<Object?, Object?>>? _events;
  int _nextId = 0;

  Stream<Map<Object?, Object?>> get _allEvents => _events ??= eventChannel
      .receiveBroadcastStream()
      .map((e) => e as Map<Object?, Object?>)
      .asBroadcastStream();

  Future<T> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return (await methodChannel.invokeMethod<T>(method, arguments)) as T;
    } on PlatformException catch (e) {
      throw TranslationException.fromPlatformException(e);
    }
  }

  static LanguageStatus _status(String name) =>
      LanguageStatus.values.byName(name);

  /// Runs [method] with a fresh id and turns the events tagged with that id
  /// into a stream. [cancelMethod] is sent when the listener cancels early.
  Stream<T> _idStream<T>({
    required String method,
    required Map<String, Object?> arguments,
    required String cancelMethod,
    required T Function(Map<Object?, Object?> event) decode,
  }) {
    late StreamController<T> controller;
    StreamSubscription<Map<Object?, Object?>>? sub;
    var finished = false;
    final id = _nextId++;

    void finish() {
      if (finished) return;
      finished = true;
      sub?.cancel();
      controller.close();
    }

    controller = StreamController<T>(
      onListen: () {
        sub = _allEvents.where((e) => e['id'] == id).listen((event) {
          if (finished) return;
          try {
            switch (event['event']) {
              case 'data':
                controller.add(decode(event['data'] as Map<Object?, Object?>));
              case 'error':
                controller.addError(
                  TranslationException.fromPlatformException(
                    PlatformException(
                      code: event['code'] as String,
                      message: event['message'] as String?,
                      details: event['details'],
                    ),
                  ),
                );
                finish();
              case 'done':
                finish();
            }
          } catch (e, st) {
            // A malformed event: fail and close the stream instead of leaving
            // an unhandled error in the zone and the stream open.
            controller.addError(e, st);
            finish();
            _invoke<void>(cancelMethod, {'id': id}).catchError((Object _) {});
          }
        }, onError: controller.addError);
        _invoke<void>(method, {...arguments, 'id': id}).catchError((Object e) {
          if (!finished) {
            controller.addError(e);
            finish();
          }
        });
      },
      onCancel: () async {
        if (finished) return;
        finished = true;
        await sub?.cancel();
        try {
          await _invoke<void>(cancelMethod, {'id': id});
        } on TranslationException {
          // Already finished on the native side.
        }
      },
    );
    return controller.stream;
  }

  @override
  Future<List<String>> supportedLanguages() async => List.unmodifiable(
    (await _invoke<List<Object?>>('supportedLanguages')).cast<String>(),
  );

  @override
  Future<LanguageStatus> languageStatus(
    String source,
    String target,
    TranslationStrategy? strategy,
  ) async => _status(
    await _invoke<String>('languageStatus', {
      'source': source,
      'target': target,
      'strategy': strategy?.name,
    }),
  );

  @override
  Future<LanguageStatus> languageStatusForText(
    String text,
    String target,
    TranslationStrategy? strategy,
  ) async => _status(
    await _invoke<String>('languageStatusForText', {
      'text': text,
      'target': target,
      'strategy': strategy?.name,
    }),
  );

  @override
  Future<LanguageStatus> prepare(
    String source,
    String target,
    TranslationStrategy? strategy,
  ) async => _status(
    await _invoke<String>('prepare', {
      'source': source,
      'target': target,
      'strategy': strategy?.name,
    }),
  );

  @override
  Future<TranslationResult> translate(
    String text,
    TranslationOptions options,
  ) async => TranslationResult.fromMap(
    await _invoke<Map<Object?, Object?>>('translate', {
      ...options.toMap(),
      'text': text,
    }),
  );

  /// Requests are sent with their index as the client identifier, so user
  /// ids may repeat or be `null` and results still map back to requests.
  static List<Map<String, String>> _batch(List<TranslationRequest> requests) =>
      [
        for (final (i, r) in requests.indexed) {'text': r.text, 'id': '$i'},
      ];

  static TranslationResult _result(
    Map<Object?, Object?> map,
    List<TranslationRequest> requests,
  ) {
    final index = int.parse(map['clientIdentifier'] as String);
    return TranslationResult.fromMap(map, id: requests[index].id);
  }

  @override
  Future<List<TranslationResult>> translateBatch(
    List<TranslationRequest> requests,
    TranslationOptions options,
  ) async {
    if (requests.isEmpty) return const [];
    final list = await _invoke<List<Object?>>('translateBatch', {
      ...options.toMap(),
      'requests': _batch(requests),
    });
    final byIndex = <int, TranslationResult>{
      for (final m in list.cast<Map<Object?, Object?>>())
        int.parse(m['clientIdentifier'] as String): _result(m, requests),
    };
    return List.unmodifiable([
      for (var i = 0; i < requests.length; i++)
        byIndex[i] ??
            (throw TranslationFailedException(
              'No translation was returned for request $i.',
            )),
    ]);
  }

  @override
  Stream<TranslationResult> translateStream(
    List<TranslationRequest> requests,
    TranslationOptions options,
  ) {
    if (requests.isEmpty) return const Stream.empty();
    return _idStream(
      method: 'startStream',
      arguments: {...options.toMap(), 'requests': _batch(requests)},
      cancelMethod: 'cancelStream',
      decode: (m) => _result(m, requests),
    );
  }

  @override
  Future<LanguageDetection> detectLanguage(
    String text, {
    required int maxCandidates,
    Map<String, double>? hints,
    List<String>? constraints,
  }) async => LanguageDetection.fromMap(
    await _invoke<Map<Object?, Object?>>('detectLanguage', {
      'text': text,
      'maxCandidates': maxCandidates,
      'hints': hints,
      'constraints': constraints,
    }),
  );
}
