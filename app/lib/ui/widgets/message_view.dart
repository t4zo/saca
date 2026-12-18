import 'package:material_ui/material_ui.dart';

/// Mensagem centralizada que continua rolável (para o "puxar para atualizar").
class MessageView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const MessageView({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message, textAlign: TextAlign.center),
                  if (onRetry != null) ...[const SizedBox(height: 16), FilledButton(onPressed: onRetry, child: const Text('Tentar novamente'))],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
