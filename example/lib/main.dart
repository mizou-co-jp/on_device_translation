import 'package:flutter/material.dart';
import 'package:on_device_translation/on_device_translation.dart';

void main() => runApp(const MaterialApp(home: ExamplePage()));

class ExamplePage extends StatefulWidget {
  const ExamplePage({super.key});

  @override
  State<ExamplePage> createState() => _ExamplePageState();
}

class _ExamplePageState extends State<ExamplePage> {
  static const _translator = OnDeviceTranslation();
  String _status = '…';

  @override
  void initState() {
    super.initState();
    _translator
        .languageStatus(source: 'en', target: 'ja')
        .then((s) => setState(() => _status = s.name))
        .catchError((Object e) => setState(() => _status = '$e'));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('on_device_translation')),
    body: Center(child: Text('en → ja: $_status')),
  );
}
