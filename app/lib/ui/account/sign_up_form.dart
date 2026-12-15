import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/widgets/button_progress.dart';

class SignUpForm extends ConsumerStatefulWidget {
  const SignUpForm({super.key});

  @override
  ConsumerState<SignUpForm> createState() => _SignUpFormState();
}

class _SignUpFormState extends ConsumerState<SignUpForm> {
  final _form = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _confirmPasswordFocusNode = FocusNode();
  bool _busy = false;

  @override
  void dispose() {
    for (final controller in [_nameController, _emailController, _passwordController, _confirmPasswordController]) {
      controller.dispose();
    }
    for (final node in [_emailFocusNode, _passwordFocusNode, _confirmPasswordFocusNode]) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _submitAsync() async {
    if (_busy || !_form.currentState!.validate()) return;

    setState(() => _busy = true);
    try {
      // Cria a conta e entra com ela. As senhas vão como foram digitadas.
      await ref
          .read(authProvider.notifier)
          .signUp(
            username: _nameController.text.trim(),
            email: _emailController.text.trim(),
            password: _passwordController.text,
            confirmPassword: _confirmPasswordController.text,
          );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.messageOf(error, fallback: 'Não foi possível criar a conta.'))));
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
            controller: _nameController,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _emailFocusNode.requestFocus(),
            decoration: const InputDecoration(labelText: 'Nome'),
            validator: (value) => (value == null || value.trim().isEmpty) ? 'Por favor, informe seu nome' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _emailController,
            focusNode: _emailFocusNode,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _passwordFocusNode.requestFocus(),
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (value) => (value == null || value.trim().isEmpty) ? 'Por favor, informe seu email' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _passwordController,
            focusNode: _passwordFocusNode,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _confirmPasswordFocusNode.requestFocus(),
            decoration: const InputDecoration(labelText: 'Senha'),
            validator: (value) {
              if (value == null || value.length < 6) return 'Informe uma senha com pelo menos 6 caracteres';
              if (!value.contains(RegExp(r'[A-Za-z]')) || !value.contains(RegExp(r'[0-9]'))) return 'Deve conter letras e números';
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _confirmPasswordController,
            focusNode: _confirmPasswordFocusNode,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submitAsync(),
            decoration: const InputDecoration(labelText: 'Confirmar Senha'),
            validator: (value) => value != _passwordController.text ? 'Senhas não conferem' : null,
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _busy ? null : _submitAsync, child: _busy ? const ButtonProgress() : const Text('Criar conta')),
          ),
        ],
      ),
    );
  }
}
