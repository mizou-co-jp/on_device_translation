import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_device_translation/on_device_translation.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'on_device_translation',
    theme: ThemeData(colorSchemeSeed: Colors.teal),
    darkTheme: ThemeData(
      colorSchemeSeed: Colors.teal,
      brightness: Brightness.dark,
    ),
    home: const ExamplePage(),
  ),
);

/// Pick languages, check and download the pair, translate (single, batch,
/// streamed) and identify the language of the input.
class ExamplePage extends StatefulWidget {
  const ExamplePage({super.key});

  @override
  State<ExamplePage> createState() => _ExamplePageState();
}

/// `null` source means "identify automatically".
const _auto = '';

class _ExamplePageState extends State<ExamplePage> {
  static const _translator = OnDeviceTranslation();

  final _input = TextEditingController(
    text: 'Good morning.\nWhere is the station?\nThank you very much.',
  );
  List<String> _languages = const ['en', 'ja'];
  String _source = _auto;
  String _target = 'ja';
  LanguageStatus? _status;
  bool _busy = false;
  String _output = '';
  LanguageDetection? _detection;
  StreamSubscription<TranslationResult>? _stream;

  @override
  void initState() {
    super.initState();
    if (OnDeviceTranslation.isSupportedPlatform) _loadLanguages();
  }

  @override
  void dispose() {
    _stream?.cancel();
    _input.dispose();
    super.dispose();
  }

  String? get _sourceOrNull => _source == _auto ? null : _source;

  Future<void> _loadLanguages() => _run(() async {
    final languages = await _translator.supportedLanguages();
    setState(() {
      _languages = languages;
      if (!languages.contains(_target)) {
        _target = languages.firstWhere(
          (l) => l.startsWith('$_target-'),
          orElse: () => languages.first,
        );
      }
    });
    await _refreshStatus();
  });

  Future<void> _refreshStatus() async {
    final status = _source == _auto
        ? await _translator.languageStatusForText(_input.text, target: _target)
        : await _translator.languageStatus(source: _source, target: _target);
    setState(() => _status = status);
  }

  /// Runs [action] with a spinner and shows typed errors as text.
  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on TranslationException catch (e) {
      setState(() => _output = _describe(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _describe(TranslationException e) => switch (e) {
    LanguageNotInstalledException() =>
      'Language data is not downloaded. Tap "Download" first.',
    UnsupportedLanguageException(:final reason) =>
      'This language pair is not supported (${reason.name}).',
    LanguageDetectionFailedException() =>
      'Could not identify the language. Pick a source language.',
    TranslationCancelledException() => 'Cancelled.',
    _ => '${e.code}: ${e.message}',
  };

  Future<void> _prepare() => _run(() async {
    final source =
        _sourceOrNull ??
        (await _translator.detectLanguage(_input.text)).language;
    if (source == null) throw const LanguageDetectionFailedException('');
    final status = await _translator.prepare(source: source, target: _target);
    setState(() {
      _status = status;
      _output = status == LanguageStatus.installed
          ? 'Ready: $source → $_target'
          : 'Not downloaded (declined or still downloading).';
    });
  });

  Future<void> _translate() => _run(() async {
    final r = await _translator.translate(
      _input.text,
      source: _sourceOrNull,
      target: _target,
      downloadIfNeeded: true,
    );
    setState(
      () => _output =
          '${r.sourceLanguage} → ${r.targetLanguage}\n\n'
          '${r.targetText}',
    );
    await _refreshStatus();
  });

  List<TranslationRequest> get _lines => [
    for (final (i, line) in _input.text.split('\n').indexed)
      if (line.trim().isNotEmpty) TranslationRequest(line, id: 'line $i'),
  ];

  Future<void> _translateBatch() => _run(() async {
    final results = await _translator.translateBatch(
      _lines,
      source: _sourceOrNull,
      target: _target,
      downloadIfNeeded: true,
    );
    setState(
      () => _output = results.map((r) => '${r.id}: ${r.targetText}').join('\n'),
    );
  });

  void _translateStream() {
    _stream?.cancel();
    setState(() => _output = '');
    _stream = _translator
        .translateStream(
          _lines,
          source: _sourceOrNull,
          target: _target,
          downloadIfNeeded: true,
        )
        .listen(
          (r) => setState(() => _output += '${r.id}: ${r.targetText}\n'),
          onError: (Object e) => setState(
            () => _output += e is TranslationException ? _describe(e) : '$e',
          ),
          onDone: () => setState(() => _stream = null),
        );
    setState(() {});
  }

  Future<void> _detect() => _run(() async {
    final d = await _translator.detectLanguage(_input.text, maxCandidates: 5);
    setState(() => _detection = d);
  });

  @override
  Widget build(BuildContext context) {
    if (!OnDeviceTranslation.isSupportedPlatform) {
      return const Scaffold(
        body: Center(child: Text('Translation requires iOS 26 or later.')),
      );
    }
    final streaming = _stream != null;
    return Scaffold(
      appBar: AppBar(title: const Text('On-device translation')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: _LanguageMenu(
                  label: 'From',
                  value: _source,
                  languages: [_auto, ..._languages],
                  onChanged: (v) {
                    setState(() => _source = v);
                    _run(_refreshStatus);
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.arrow_forward),
              ),
              Expanded(
                child: _LanguageMenu(
                  label: 'To',
                  value: _target,
                  languages: _languages,
                  onChanged: (v) {
                    setState(() => _target = v);
                    _run(_refreshStatus);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Status: ${_status?.name ?? '-'}'),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: _busy || _status == LanguageStatus.installed
                    ? null
                    : _prepare,
                icon: const Icon(Icons.download),
                label: const Text('Download'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _input,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Text',
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _busy ? null : _translate,
                child: const Text('Translate'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : _translateBatch,
                child: const Text('Batch (per line)'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : streaming
                    ? () {
                        _stream?.cancel();
                        setState(() => _stream = null);
                      }
                    : _translateStream,
                child: Text(streaming ? 'Stop stream' : 'Stream (per line)'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : _detect,
                child: const Text('Detect language'),
              ),
            ],
          ),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 16),
          if (_detection case final d?) ...[
            Text(
              'Detected: ${d.language ?? 'undetermined'}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final c in d.candidates)
              Row(
                children: [
                  SizedBox(width: 72, child: Text(c.language)),
                  Expanded(child: LinearProgressIndicator(value: c.confidence)),
                  SizedBox(
                    width: 56,
                    child: Text(
                      '${(c.confidence * 100).toStringAsFixed(1)}%',
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 16),
          ],
          SelectableText(_output),
        ],
      ),
    );
  }
}

class _LanguageMenu extends StatelessWidget {
  const _LanguageMenu({
    required this.label,
    required this.value,
    required this.languages,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> languages;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    // initialValue is read once; rebuild when the list or value changes.
    key: ValueKey('$value/${languages.length}'),
    initialValue: languages.contains(value) ? value : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final l in languages)
        DropdownMenuItem(value: l, child: Text(l == _auto ? 'Auto-detect' : l)),
    ],
    onChanged: (v) => v == null ? null : onChanged(v),
  );
}
