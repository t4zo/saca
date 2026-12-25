import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/account/form_fields.dart';
import 'package:saca/ui/widgets/button_progress.dart';

/// "Esqueci a senha": pede um código por e-mail e, com ele, cria uma senha
/// nova e já entra na conta.
class ResetPasswordPage extends ConsumerStatefulWidget {
  /// Já preenchido com o que foi digitado na tela de entrar.
  final String email;

  /// O "Lembrar de mim" escolhido na tela de entrar.
  final bool remember;

  const ResetPasswordPage({super.key, this.email = '', this.remember = true});

  static Future<void> open(BuildContext context, {required String email, required bool remember}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ResetPasswordPage(email: email, remember: remember),
    ),
  );

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _emailForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  late final _emailController = TextEditingController(text: widget.email);
  final _codeController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  final _newFocusNode = FocusNode();
  final _confirmFocusNode = FocusNode();
  bool _busy = false;

  /// `false`: pede o e-mail. `true`: pede o código e a senha nova.
  bool _hasCode = false;

  String get _email => _emailController.text.trim();

  @override
  void dispose() {
    for (final controller in [_emailController, _codeController, _newController, _confirmController]) {
      controller.dispose();
    }
    _newFocusNode.dispose();
    _confirmFocusNode.dispose();
    super.dispose();
  }

  /// Executa [action] com os botões travados e mostra o erro, se houver.
  Future<void> _runAsync(Future<void> Function() action, {required String fallback}) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(AppException.messageOf(error, fallback: fallback))));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _sendCodeAsync() async {
    if (!_emailForm.currentState!.validate()) return;
    await _runAsync(() async {
      await ref.read(authProvider.notifier).requestPasswordReset(_email);
      if (mounted) setState(() => _hasCode = true);
    }, fallback: 'Não foi possível enviar o código.');
  }

  void _useExistingCode() {
    if (_emailForm.currentState!.validate()) setState(() => _hasCode = true);
  }

  Future<void> _resetAsync() async {
    if (!_passwordForm.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    await _runAsync(() async {
      // A senha vai como foi digitada (sem trim).
      await ref
          .read(authProvider.notifier)
          .resetPassword(email: _email, code: _codeController.text.trim(), newPassword: _newController.text, remember: widget.remember);
      messenger.showSnackBar(const SnackBar(content: Text('Senha nova criada. Você já entrou na conta.')));
      if (mounted) Navigator.of(context).pop();
    }, fallback: 'Não foi possível criar a senha nova.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Esqueci a senha')),
      body: SafeArea(
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(32, 16, 32, 24), child: _hasCode ? _buildPasswordStep() : _buildEmailStep()),
      ),
    );
  }

  Widget _buildEmailStep() {
    return Form(
      key: _emailForm,
      child: Column(
        children: [
          const Text('Informe o email da sua conta. Vamos enviar um código para você criar uma senha nova.'),
          const SizedBox(height: 16),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _sendCodeAsync(),
            decoration: const InputDecoration(labelText: 'Email'),
            validator: validateEmail,
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _busy ? null : _sendCodeAsync, child: _busy ? const ButtonProgress() : const Text('Enviar código')),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: _busy ? null : _useExistingCode, child: const Text('Já tenho um código')),
        ],
      ),
    );
  }

  Widget _buildPasswordStep() {
    return Form(
      key: _passwordForm,
      child: Column(
        children: [
          // A API não diz se a conta existe, então a mensagem também não
          Text('Se $_email tiver uma conta, o código chega em alguns minutos e vale por 30 minutos. Procure também no spam.'),
          const SizedBox(height: 16),
          TextFormField(
            controller: _codeController,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _newFocusNode.requestFocus(),
            decoration: const InputDecoration(labelText: 'Código', hintText: 'ABCD-2345'),
            validator: (value) => (value == null || value.trim().isEmpty) ? 'Por favor, informe o código' : null,
          ),
          const SizedBox(height: 12),
          PasswordField(
            controller: _newController,
            focusNode: _newFocusNode,
            label: 'Senha nova',
            helperText: newPasswordHint,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _confirmFocusNode.requestFocus(),
            validator: validateNewPassword,
          ),
          const SizedBox(height: 12),
          PasswordField(
            controller: _confirmController,
            focusNode: _confirmFocusNode,
            label: 'Confirmar senha nova',
            onFieldSubmitted: (_) => _resetAsync(),
            validator: (value) => value != _newController.text ? 'Senhas não conferem' : null,
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _busy ? null : _resetAsync, child: _busy ? const ButtonProgress() : const Text('Criar senha nova')),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: _busy ? null : () => setState(() => _hasCode = false), child: const Text('Não recebi o código')),
        ],
      ),
    );
  }
}
