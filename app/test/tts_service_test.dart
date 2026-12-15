import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:saca/services/tts_service.dart';

class FakeFlutterTts extends FlutterTts {
  final List<String> calls = [];

  @override
  Future<dynamic> setLanguage(String language) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    calls.add('setLanguage:$language');
    return 1;
  }

  @override
  Future<dynamic> setSpeechRate(double rate) async => calls.add('setSpeechRate');

  @override
  Future<dynamic> setVolume(double volume) async => calls.add('setVolume');

  @override
  Future<dynamic> setPitch(double pitch) async => calls.add('setPitch');

  @override
  Future<dynamic> setSharedInstance(bool sharedSession) async => calls.add('setSharedInstance');

  @override
  Future<dynamic> stop() async => calls.add('stop');

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async => calls.add('speak:$text');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a primeira fala já sai em pt-BR (B8)', () async {
    final tts = FakeFlutterTts();
    await TtsService(tts).speak('água');

    expect(tts.calls.indexOf('setLanguage:pt-BR'), lessThan(tts.calls.indexOf('speak:água')));
    expect(tts.calls.where((call) => call.startsWith('setVoice')), isEmpty);
  });

  test('uma nova fala interrompe a anterior', () async {
    final tts = FakeFlutterTts();
    await TtsService(tts).speak('água');

    expect(tts.calls.sublist(tts.calls.length - 2), ['stop', 'speak:água']);
  });
}
