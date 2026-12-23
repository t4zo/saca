import 'package:material_ui/material_ui.dart';

class SacaLogo extends StatelessWidget {
  const SacaLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      // O PNG é preto sobre transparente: pinta com a cor do texto para
      // continuar visível no tema escuro.
      child: Image.asset('assets/images/logo.png', scale: 4, semanticLabel: 'Logo SACA', color: Theme.of(context).colorScheme.onSurface),
    );
  }
}
