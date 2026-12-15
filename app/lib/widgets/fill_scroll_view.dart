import 'package:flutter/material.dart';

/// Rolagem que ocupa pelo menos a altura disponível.
///
/// Substitui alturas fixas como `size.height - padding.top - 56`, que
/// estouravam em telas pequenas, na horizontal, com o teclado aberto ou com
/// fonte ampliada. O conteúdo se distribui na tela quando cabe e rola quando
/// não cabe.
class FillScrollView extends StatelessWidget {
  final Widget child;

  const FillScrollView({Key? key, required this.child}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: IntrinsicHeight(child: child),
        ),
      ),
    );
  }
}
