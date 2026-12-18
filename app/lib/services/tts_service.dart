import 'package:flutter_tts/flutter_tts.dart';
import 'package:saca/data/models/app_settings.dart';

/// Uma voz do sistema.
class TtsVoice {
  final String name;
  final String locale;

  const TtsVoice({required this.name, required this.locale});
}

class TtsService {
  final FlutterTts _flutterTts;
  late final Future<void> _configured;

  TtsService([FlutterTts? flutterTts]) : _flutterTts = flutterTts ?? FlutterTts() {
    // Configura antes da primeira fala; antes isso só acontecia quando a
    // primeira fala já tinha começado, então ela saía no idioma do aparelho.
    _configured = _configureAsync();
  }

  Future<void> _configureAsync() async {
    try {
      await _flutterTts.setLanguage('pt-BR');
      await _flutterTts.setSpeechRate(AppSettings.defaultSpeechRate);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(AppSettings.defaultPitch);
      // Sem forçar o nome da voz: "Karen" é uma voz em inglês do iOS.
      // O sistema escolhe a voz padrão do idioma configurado acima.
    } catch (_) {
      // Sem motor de TTS disponível: fala com as configurações padrão.
    }

    try {
      await _flutterTts.setSharedInstance(true); // Só existe no iOS.
    } catch (_) {}
  }

  /// Aplica velocidade, tom e voz escolhidos nos Ajustes.
  Future<void> applySettings(AppSettings settings) async {
    await _configured;
    try {
      await _flutterTts.setSpeechRate(settings.speechRate);
      await _flutterTts.setPitch(settings.pitch);
      final voiceName = settings.voiceName;
      if (voiceName != null) {
        await _flutterTts.setVoice({'name': voiceName, 'locale': settings.voiceLocale ?? 'pt-BR'});
      } else {
        await _flutterTts.setLanguage('pt-BR'); // Volta para a voz padrão do idioma.
      }
    } catch (_) {}
  }

  /// Vozes em português instaladas no aparelho.
  Future<List<TtsVoice>> portugueseVoices() async {
    try {
      final voices = await _flutterTts.getVoices as List? ?? const [];
      final result = <TtsVoice>[
        for (final voice in voices)
          if (voice is Map && '${voice['locale']}'.toLowerCase().startsWith('pt')) TtsVoice(name: '${voice['name']}', locale: '${voice['locale']}'),
      ];
      result.sort((a, b) => a.name.compareTo(b.name));
      return result;
    } catch (_) {
      return const [];
    }
  }

  Future<void> speak(String text) async {
    await _configured;
    await _flutterTts.stop();
    await _flutterTts.speak(text);
  }
}
