import 'package:flutter_tts/flutter_tts.dart';

class TtsService {
  late final FlutterTts _flutterTts;

  TtsService() {
    this._flutterTts = new FlutterTts();

    this._flutterTts.setStartHandler(() async {
      await configureTts();
    });
  }

  FlutterTts get flutterTts => _flutterTts;

  Future configureTts() async {
    _flutterTts.setLanguage('pt-BR');
    _flutterTts.setVoice({"name": "Karen", "locale": "pt-br"});
    _flutterTts.setSharedInstance(true);
    _flutterTts.setSpeechRate(0.5);
    _flutterTts.setVolume(1.0);
    _flutterTts.setPitch(1.0);
  }

  Future speak(String text) async {
    _flutterTts.speak(text);
  }
}
