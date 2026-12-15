import 'package:flutter_tts/flutter_tts.dart';

class TtsService {
  final FlutterTts _flutterTts;
  late final Future<void> _configured;

  TtsService([FlutterTts? flutterTts]) : _flutterTts = flutterTts ?? FlutterTts() {
    // Configura antes da primeira fala; antes isso só acontecia quando a
    // primeira fala já tinha começado, então ela saía no idioma do aparelho.
    _configured = _configureAsync();
  }

  FlutterTts get flutterTts => _flutterTts;

  Future<void> _configureAsync() async {
    try {
      await _flutterTts.setLanguage('pt-BR');
      await _flutterTts.setSpeechRate(0.5);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);
      // Sem forçar o nome da voz: "Karen" é uma voz em inglês do iOS.
      // O sistema escolhe a voz padrão do idioma configurado acima.
    } catch (_) {
      // Sem motor de TTS disponível: fala com as configurações padrão.
    }

    try {
      await _flutterTts.setSharedInstance(true); // Só existe no iOS.
    } catch (_) {}
  }

  Future<void> speak(String text) async {
    await _configured;
    await _flutterTts.stop();
    await _flutterTts.speak(text);
  }
}
