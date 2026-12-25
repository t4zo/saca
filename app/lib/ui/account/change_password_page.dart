import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/account/form_fields.dart';
import 'package:saca/ui/widgets/button_progress.dart';

/// Troca a senha de quem está logado, confirmando a atual.
class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ChangePasswordPage()));

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _form = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  final _newFocusNode = FocusNode();
  final _confirmFocusNode = FocusNode();
  bool _busy = false;

  @override
  void dispose() {
    for (final controller in [_currentController, _newController, _confirmController]) {
      controller.dispose();
    }
    _newFocusNode.dispose();
    _confirmFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submitAsync() async {
    if (_busy || !_form.currentState!.validate()) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      // As senhas vão como foram digitadas (sem trim).
      await ref.read(authProvider.notifier).changePassword(currentPassword: _currentController.text, newPassword: _newController.text);
      messenger.showSnackBar(const SnackBar(content: Text('Senha trocada. Os outros aparelhos saíram da conta.')));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(AppException.messageOf(error, fallback: 'Não foi possível trocar a senha.'))));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trocar senha')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 16, 32, 24),
          child: Form(
            key: _form,
            child: Column(
              children: [
                const Text('Os outros aparelhos que usam esta conta vão precisar entrar de novo, com a senha nova.'),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _currentController,
                  label: 'Senha atual',
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _newFocusNode.requestFocus(),
                  validator: (value) => (value == null || value.isEmpty) ? 'Por favor, informe sua senha atual' : null,
                ),
                const SizedBox(height: 12),
                PasswordField(
                  controller: _newController,
                  focusNode: _newFocusNode,
                  label: 'Senha nova',
                  helperText: newPasswordHint,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _confirmFocusNode.requestFocus(),
                  validator: (value) => validateNewPassword(value) ?? (value == _currentController.text ? 'Escolha uma senha diferente da atual' : null),
                ),
                const SizedBox(height: 12),
                PasswordField(
                  controller: _confirmController,
                  focusNode: _confirmFocusNode,
                  label: 'Confirmar senha nova',
                  onFieldSubmitted: (_) => _submitAsync(),
                  validator: (value) => value != _newController.text ? 'Senhas não conferem' : null,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: _busy ? null : _submitAsync, child: _busy ? const ButtonProgress() : const Text('Salvar senha nova')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
