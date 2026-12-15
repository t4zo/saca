import 'package:material_ui/material_ui.dart';

/// Tema Material 3 do SACA, claro ou escuro.
ThemeData buildSacaTheme(Brightness brightness) {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.purple, brightness: brightness),
    fontFamily: 'Quicksand',
  );
}
