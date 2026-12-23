import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/widgets/button_progress.dart';

/// Confirma e remove a conta. Fecha com "" em caso de sucesso, com a
/// mensagem de erro em caso de falha, ou com `null` se cancelado.
class RemoveAccountDialog extends ConsumerStatefulWidget {
  const RemoveAccountDialog({super.key});

  @override
  ConsumerState<RemoveAccountDialog> createState() => _RemoveAccountDialogState();
}

class _RemoveAccountDialogState extends ConsumerState<RemoveAccountDialog> {
  bool _removing = false;

  Future<void> _removeAsync() async {
    setState(() => _removing = true);
    String result;
    try {
      // Só sai da conta depois que a API confirmou a remoção.
      await ref.read(authProvider.notifier).removeAccount();
      result = '';
    } catch (error) {
      result = AppException.messageOf(error, fallback: 'Não foi possível remover a conta.');
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Remover Conta'),
      content: const Text('Deseja realmente remover a conta?'),
      actions: [
        TextButton(onPressed: _removing ? null : () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        TextButton(
          onPressed: _removing ? null : _removeAsync,
          child: _removing ? const ButtonProgress() : Text('Remover', style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ),
      ],
    );
  }
}
