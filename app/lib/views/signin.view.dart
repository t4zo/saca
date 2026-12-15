import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/providers.dart';
import 'package:saca/view-models/signin.viewmodel.dart';
import 'package:saca/widgets/fill_scroll_view.dart';

class SignInView extends ConsumerStatefulWidget {
  static const routeName = '/signin';

  const SignInView({super.key});

  @override
  _SignInViewState createState() => _SignInViewState();
}

class _SignInViewState extends ConsumerState<SignInView> {
  final _form = GlobalKey<FormState>();
  final _passwordFocusNode = FocusNode();

  final SignInViewModel signInViewModel = SignInViewModel.empty();

  @override
  void dispose() {
    _passwordFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider.select((state) => state.user));
    final isAuthenticated = user != null;

    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: FillScrollView(
            child: Column(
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
                    child: Builder(builder: (context) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          TextFormField(
                            // Recria o campo ao entrar/sair para atualizar o valor inicial.
                            key: ValueKey('email-$isAuthenticated'),
                            initialValue: user?.email ?? '',
                            enabled: !isAuthenticated,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_passwordFocusNode),
                            decoration: const InputDecoration(labelText: 'Email'),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) return 'Por favor, informe seu email';
                              return null;
                            },
                            onSaved: (value) => signInViewModel.email = value!.trim(),
                          ),
                          if (!isAuthenticated) ...[
                            SizedBox(height: 20),
                            TextFormField(
                              obscureText: true,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.done,
                              focusNode: _passwordFocusNode,
                              onFieldSubmitted: (_) => _handleSignInAndSignOutAsync(),
                              decoration: const InputDecoration(labelText: 'Senha'),
                              validator: (value) {
                                if (value == null || value.isEmpty) return 'Por favor, informe sua senha';
                                return null;
                              },
                              // A senha é enviada exatamente como foi digitada (sem trim).
                              onSaved: (value) => signInViewModel.password = value!,
                            ),
                          ],
                          SizedBox(height: 10),
                          if (isAuthenticated)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: _confirmRemoveAccountAsync,
                                child: Text('Remover conta', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
                              ),
                            ),
                        ],
                      );
                    }),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: ElevatedButton(
                    style: ButtonStyle(backgroundColor: WidgetStateProperty.all(Theme.of(context).primaryColor)),
                    onPressed: signInViewModel.busy ? null : _handleSignInAndSignOutAsync,
                    child: signInViewModel.busy
                        ? SizedBox(
                            height: 15,
                            width: 15,
                            child: const CircularProgressIndicator(
                              strokeWidth: 3,
                              color: Colors.white,
                            ))
                        : Text(isAuthenticated ? 'Sair' : 'Entrar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleSignInAndSignOutAsync() async {
    final sessionStore = ref.read(sessionProvider.notifier);

    if (ref.read(userProvider).isAuthenticated) {
      await sessionStore.signOutAsync();
      return;
    }

    final form = _form.currentState;
    if (form == null || !form.validate()) return;
    form.save();

    setState(() => signInViewModel.busy = true);
    final result = await sessionStore.signInAsync(signInViewModel);
    if (!mounted) return;
    setState(() => signInViewModel.busy = false);

    // Em caso de sucesso, a TabsScreen volta para a aba de imagens.
    if (result.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
    }
  }

  Future<void> _confirmRemoveAccountAsync() async {
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RemoveAccountDialog(),
    );

    if (!mounted || result == null) return;

    if (result.isEmpty) {
      // Só sai depois que a API confirmou a remoção.
      await ref.read(sessionProvider.notifier).signOutAsync();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Conta removida com sucesso.')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
    }
  }
}

/// Diálogo com o próprio estado de carregamento: antes o `setState` era da
/// tela de fundo e o indicador nunca aparecia.
/// Fecha com "" em caso de sucesso, a mensagem de erro, ou `null` se cancelado.
class _RemoveAccountDialog extends ConsumerStatefulWidget {
  @override
  _RemoveAccountDialogState createState() => _RemoveAccountDialogState();
}

class _RemoveAccountDialogState extends ConsumerState<_RemoveAccountDialog> {
  bool _removing = false;

  Future<void> _removeAsync() async {
    setState(() => _removing = true);
    final result = await ref.read(userProvider.notifier).removeAsync();
    if (!mounted) return;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Remover Conta'),
      content: Text('Deseja realmente remover a conta?'),
      actions: [
        TextButton(onPressed: _removing ? null : () => Navigator.of(context).pop(), child: Text('Cancelar')),
        TextButton(
          onPressed: _removing ? null : _removeAsync,
          child: _removing
              ? SizedBox(height: 15, width: 15, child: const CircularProgressIndicator(strokeWidth: 3))
              : Text('Remover', style: TextStyle(color: Colors.red)),
        ),
      ],
    );
  }
}
