import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/account/form_fields.dart';
import 'package:saca/ui/account/reset_password_page.dart';
import 'package:saca/ui/widgets/button_progress.dart';

class SignInForm extends ConsumerStatefulWidget {
  const SignInForm({super.key});

  @override
  ConsumerState<SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends ConsumerState<SignInForm> {
  final _form = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  bool _busy = false;
  bool _remember = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submitAsync() async {
    if (_busy || !_form.currentState!.validate()) return;

    setState(() => _busy = true);
    try {
      // A senha vai exatamente como foi digitada (sem trim).
      await ref.read(authProvider.notifier).signIn(email: _emailController.text.trim(), password: _passwordController.text, remember: _remember);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.messageOf(error, fallback: 'Não foi possível entrar.'))));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        children: [
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _passwordFocusNode.requestFocus(),
            decoration: const InputDecoration(labelText: 'Email'),
            validator: validateEmail,
          ),
          const SizedBox(height: 16),
          PasswordField(
            controller: _passwordController,
            focusNode: _passwordFocusNode,
            label: 'Senha',
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submitAsync(),
            validator: (value) => (value == null || value.isEmpty) ? 'Por favor, informe sua senha' : null,
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _remember,
            onChanged: _busy ? null : (value) => setState(() => _remember = value ?? true),
            title: const Text('Lembrar de mim'),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _busy ? null : _submitAsync, child: _busy ? const ButtonProgress() : const Text('Entrar')),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : () => ResetPasswordPage.open(context, email: _emailController.text.trim(), remember: _remember),
            child: const Text('Esqueci a senha'),
          ),
        ],
      ),
    );
  }
}
