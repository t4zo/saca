import 'package:material_ui/material_ui.dart';

/// Indicador pequeno para usar dentro de um botão enquanto ele trabalha.
class ButtonProgress extends StatelessWidget {
  const ButtonProgress({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2.5));
  }
}
