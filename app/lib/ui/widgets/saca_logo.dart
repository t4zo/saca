import 'package:material_ui/material_ui.dart';

class SacaLogo extends StatelessWidget {
  const SacaLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Image.asset('assets/images/logo.png', scale: 4, semanticLabel: 'Logo SACA'),
    );
  }
}
