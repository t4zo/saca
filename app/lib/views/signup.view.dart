import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/providers.dart';
import 'package:saca/view-models/signup.viewmodel.dart';
import 'package:saca/widgets/fill_scroll_view.dart';

class SignUpView extends ConsumerStatefulWidget {
  static const routeName = '/signup';

  const SignUpView({super.key});

  @override
  _SignUpScreenView createState() => _SignUpScreenView();
}

class _SignUpScreenView extends ConsumerState<SignUpView> {
  final _form = GlobalKey<FormState>();

  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _confirmPasswordFocusNode = FocusNode();

  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final signUpViewModel = SignUpViewModel.empty();
  bool _busy = false;

  @override
  void dispose() {
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _confirmPasswordFocusNode.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: FillScrollView(
            child: Builder(builder: (context) {
              return Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Image.asset(
                      'assets/images/logo.png',
                      scale: 4,
                      semanticLabel: 'Logo SACA',
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: MediaQuery.of(context).size.width * 0.15),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          TextFormField(
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_emailFocusNode),
                            decoration: InputDecoration(
                              labelText: 'Nome',
                            ),
                            validator: (value) {
                              if (value!.isEmpty) return 'Por favor, informe seu nome';
                              return null;
                            },
                            onSaved: (value) => signUpViewModel.username = value!.trim(),
                          ),
                          SizedBox(
                            height: 10,
                          ),
                          TextFormField(
                            focusNode: _emailFocusNode,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_passwordFocusNode),
                            decoration: InputDecoration(
                              labelText: 'Email',
                            ),
                            validator: (value) {
                              if (value!.isEmpty) return 'Por favor, informe seu email';
                              return null;
                            },
                            onSaved: (value) => signUpViewModel.email = value!.trim(),
                          ),
                          SizedBox(
                            height: 10,
                          ),
                          TextFormField(
                            controller: _passwordController,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_confirmPasswordFocusNode),
                            autocorrect: false,
                            obscureText: true,
                            textCapitalization: TextCapitalization.none,
                            decoration: InputDecoration(
                              labelText: 'Senha',
                            ),
                            validator: (value) {
                              if (value!.length < 6) return 'Informe uma senha maior que 5 caractéres';
                              if (!value.contains(RegExp(r'[A-Za-z]')) || !value.contains(RegExp(r'[0-9]'))) return 'Deve conter letras e números';
                              if (value != _confirmPasswordController.text) return 'Senhas não conferem';
                              return null;
                            },
                            // A senha é enviada exatamente como foi digitada (sem trim).
                            onSaved: (value) => signUpViewModel.password = value!,
                          ),
                          SizedBox(
                            height: 10,
                          ),
                          TextFormField(
                            controller: _confirmPasswordController,
                            focusNode: _confirmPasswordFocusNode,
                            textInputAction: TextInputAction.done,
                            autocorrect: false,
                            obscureText: true,
                            textCapitalization: TextCapitalization.none,
                            decoration: InputDecoration(
                              labelText: 'Confirmar Senha',
                            ),
                            validator: (value) {
                              if (value != _passwordController.text) return 'Senhas não conferem';
                              return null;
                            },
                            onSaved: (value) => signUpViewModel.confirmPassword = value!,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: ElevatedButton(
                        style: ButtonStyle(backgroundColor: WidgetStateProperty.all(Theme.of(context).primaryColor)),
                        // Em caso de sucesso, a TabsScreen volta para a aba de imagens.
                        onPressed: _busy ? null : _handleSignUpAsync,
                        child: _busy
                            ? SizedBox(height: 15, width: 15, child: const CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                            : Text('Registrar')),
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Future<void> _handleSignUpAsync() async {
    final isValid = _form.currentState!.validate();
    if (!isValid) return;

    _form.currentState!.save();

    setState(() => _busy = true);
    // Cria a conta e entra com ela (um único login).
    final response = await ref.read(sessionProvider.notifier).signUpAsync(signUpViewModel);
    if (!mounted) return;
    setState(() => _busy = false);

    if (response.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(response)));
    } else {
      _form.currentState?.reset();
      _passwordController.clear();
      _confirmPasswordController.clear();
    }
  }
}
