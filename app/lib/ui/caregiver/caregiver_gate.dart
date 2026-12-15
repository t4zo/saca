import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/providers.dart';
import 'package:saca/state/caregiver_notifier.dart';

/// Libera o acesso do cuidador: sem PIN definido, libera direto; com PIN,
/// pede o número. Retorna `true` se liberou.
Future<bool> ensureCaregiverAccess(BuildContext context, WidgetRef ref) async {
  if (ref.read(caregiverUnlockedProvider)) return true;

  final pin = await ref.read(caregiverPinProvider.future);
  if (pin == null) return true;
  if (!context.mounted) return false;

  final unlocked =
      await showDialog<bool>(
        context: context,
        builder: (_) => _EnterPinDialog(pin: pin),
      ) ??
      false;
  if (unlocked) ref.read(caregiverUnlockedProvider.notifier).unlock();
  return unlocked;
}

/// Pede um PIN novo duas vezes. Retorna o PIN ou `null` se cancelado.
Future<String?> showCreatePinDialog(BuildContext context) => showDialog<String>(context: context, builder: (_) => const _CreatePinDialog());

class _PinField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? errorText;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  const _PinField({required this.controller, required this.label, this.errorText, this.autofocus = false, this.onSubmitted});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      obscureText: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
      decoration: InputDecoration(labelText: label, errorText: errorText),
      onSubmitted: onSubmitted,
    );
  }
}

class _EnterPinDialog extends ConsumerStatefulWidget {
  final String pin;

  const _EnterPinDialog({required this.pin});

  @override
  ConsumerState<_EnterPinDialog> createState() => _EnterPinDialogState();
}

class _EnterPinDialogState extends ConsumerState<_EnterPinDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text == widget.pin) {
      Navigator.of(context).pop(true);
    } else {
      _controller.clear();
      setState(() => _error = 'PIN incorreto');
    }
  }

  Future<void> _forgotPinAsync() async {
    final isAuthenticated = ref.read(authProvider).value != null;
    if (!isAuthenticated) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Esqueci o PIN'),
          content: const Text(
            'Entre na sua conta para trocar o PIN usando a sua senha. '
            'Sem conta, é preciso apagar os dados do app nas configurações do aparelho (as preferências voltam ao padrão).',
          ),
          actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Entendi'))],
        ),
      );
      return;
    }

    final removed = await showDialog<bool>(context: context, builder: (_) => const _ResetPinWithPasswordDialog()) ?? false;
    if (removed && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Área do cuidador'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Digite o PIN para continuar.'),
          const SizedBox(height: 8),
          _PinField(controller: _controller, label: 'PIN', errorText: _error, autofocus: true, onSubmitted: (_) => _submit()),
        ],
      ),
      actions: [
        TextButton(onPressed: _forgotPinAsync, child: const Text('Esqueci o PIN')),
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
        FilledButton(onPressed: _submit, child: const Text('Entrar')),
      ],
    );
  }
}

class _ResetPinWithPasswordDialog extends ConsumerStatefulWidget {
  const _ResetPinWithPasswordDialog();

  @override
  ConsumerState<_ResetPinWithPasswordDialog> createState() => _ResetPinWithPasswordDialogState();
}

class _ResetPinWithPasswordDialogState extends ConsumerState<_ResetPinWithPasswordDialog> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submitAsync() async {
    if (_busy || _controller.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).verifyPassword(_controller.text);
      await ref.read(caregiverPinProvider.notifier).clearPin();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = AppException.messageOf(error, fallback: 'Não foi possível conferir a senha.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Remover o PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Digite a senha da sua conta. O PIN será removido e você poderá criar outro nos Ajustes.'),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: 'Senha', errorText: _error),
            onSubmitted: (_) => _submitAsync(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
        FilledButton(onPressed: _busy ? null : _submitAsync, child: const Text('Remover PIN')),
      ],
    );
  }
}

class _CreatePinDialog extends StatefulWidget {
  const _CreatePinDialog();

  @override
  State<_CreatePinDialog> createState() => _CreatePinDialogState();
}

class _CreatePinDialogState extends State<_CreatePinDialog> {
  final _pin = TextEditingController();
  final _confirmation = TextEditingController();
  String? _pinError;
  String? _confirmationError;

  @override
  void dispose() {
    _pin.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() {
      _pinError = CaregiverPinNotifier.validPin.hasMatch(_pin.text) ? null : 'Use de 4 a 8 números';
      _confirmationError = _pinError == null && _confirmation.text != _pin.text ? 'Os PINs não conferem' : null;
    });
    if (_pinError == null && _confirmationError == null) Navigator.of(context).pop(_pin.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Criar PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Com PIN, o modo edição, os Ajustes e a Conta só abrem com o número.'),
          const SizedBox(height: 8),
          _PinField(controller: _pin, label: 'Novo PIN', errorText: _pinError, autofocus: true),
          _PinField(controller: _confirmation, label: 'Repita o PIN', errorText: _confirmationError, onSubmitted: (_) => _submit()),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _submit, child: const Text('Salvar')),
      ],
    );
  }
}
