/// Tamanho das imagens na prancha.
enum TileSize {
  small('Pequeno', 110),
  medium('Médio', 150),
  large('Grande', 220);

  final String label;

  /// Largura máxima de cada imagem: a grade cabe quantas colunas couberem,
  /// o que também ajusta tablets e o modo paisagem.
  final double maxExtent;

  const TileSize(this.label, this.maxExtent);
}

/// Preferências do app (não são dados sensíveis).
class AppSettings {
  static const defaultSpeechRate = 0.5;
  static const defaultPitch = 1.0;

  final TileSize tileSize;

  /// Tocar nas imagens também monta uma frase, que pode ser falada inteira.
  final bool phraseBar;

  final double speechRate;
  final double pitch;

  /// Voz escolhida (`null`: a padrão do sistema para pt-BR).
  final String? voiceName;
  final String? voiceLocale;

  const AppSettings({
    this.tileSize = TileSize.medium,
    this.phraseBar = false,
    this.speechRate = defaultSpeechRate,
    this.pitch = defaultPitch,
    this.voiceName,
    this.voiceLocale,
  });

  AppSettings copyWith({TileSize? tileSize, bool? phraseBar, double? speechRate, double? pitch}) => AppSettings(
    tileSize: tileSize ?? this.tileSize,
    phraseBar: phraseBar ?? this.phraseBar,
    speechRate: speechRate ?? this.speechRate,
    pitch: pitch ?? this.pitch,
    voiceName: voiceName,
    voiceLocale: voiceLocale,
  );

  AppSettings withVoice(String? name, String? locale) =>
      AppSettings(tileSize: tileSize, phraseBar: phraseBar, speechRate: speechRate, pitch: pitch, voiceName: name, voiceLocale: name == null ? null : locale);

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    tileSize: TileSize.values.asNameMap()[json['tileSize']] ?? TileSize.medium,
    phraseBar: json['phraseBar'] as bool? ?? false,
    speechRate: (json['speechRate'] as num?)?.toDouble() ?? defaultSpeechRate,
    pitch: (json['pitch'] as num?)?.toDouble() ?? defaultPitch,
    voiceName: json['voiceName'] as String?,
    voiceLocale: json['voiceLocale'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'tileSize': tileSize.name,
    'phraseBar': phraseBar,
    'speechRate': speechRate,
    'pitch': pitch,
    'voiceName': voiceName,
    'voiceLocale': voiceLocale,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.tileSize == tileSize &&
      other.phraseBar == phraseBar &&
      other.speechRate == speechRate &&
      other.pitch == pitch &&
      other.voiceName == voiceName &&
      other.voiceLocale == voiceLocale;

  @override
  int get hashCode => Object.hash(tileSize, phraseBar, speechRate, pitch, voiceName, voiceLocale);
}
