import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/providers.dart';
import 'package:saca/view-models/signin.viewmodel.dart';
import 'package:saca/views/categories.view.dart';

class SignInView extends ConsumerStatefulWidget {
  static const routeName = '/signin';

  @override
  _SignInViewState createState() => _SignInViewState();
}

class _SignInViewState extends ConsumerState<SignInView> {
  final _form = GlobalKey<FormState>();
  final _passwordFocusNode = FocusNode();

  var removingAccount = false;
  var _initialValues = {'email': '', 'password': ''};
  // var signInViewModel = SignInViewModel(email: _initialValues['email'], password: _initialValues['password'], busy: false, remember: false);
  var signInViewModel = SignInViewModel(email: '', password: '', busy: false, remember: false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final _isAuthenticated = ref.watch(userProvider.notifier.select((value) => value.isAuthenticated()));
    final _user = ref.watch(userProvider).user;

    if (_isAuthenticated) {
      _initialValues = {
        'email': _user!.email,
        'password': '**********',
      };
    }
  }

  @override
  void dispose() {
    super.dispose();

    _passwordFocusNode.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).requestFocus(FocusNode()),
          child: SingleChildScrollView(
            child: Consumer(builder: (context, ref, child) {
              final _isAuthenticated = ref.watch(userProvider.notifier.select((value) => value.isAuthenticated()));
              return Container(
                height: MediaQuery.of(context).size.height - MediaQuery.of(context).padding.top - 56,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    Container(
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
                              initialValue: _initialValues['email'],
                              enabled: !_isAuthenticated,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_passwordFocusNode),
                              decoration: const InputDecoration(labelText: 'Email'),
                              validator: (value) {
                                if (value!.isEmpty) return 'Por favor, informe seu email';
                                return null;
                              },
                              onSaved: (value) => signInViewModel.email = value!.trim(),
                            ),
                            SizedBox(
                              height: 20,
                            ),
                            TextFormField(
                              // initialValue: _initialValues['password'],
                              obscureText: true,
                              enabled: !_isAuthenticated,
                              textInputAction: TextInputAction.done,
                              focusNode: _passwordFocusNode,
                              decoration: const InputDecoration(labelText: 'Senha'),
                              validator: (value) {
                                if (value!.isEmpty) return 'Por favor, informe sua senha';
                                return null;
                              },
                              onSaved: (value) => signInViewModel.password = value!.trim(),
                            ),
                            SizedBox(
                              height: 10,
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 0),
                                child: TextButton(
                                  child: ref.watch(userProvider.notifier.select((value) => value.isAuthenticated()))
                                      ? Text('Remover conta', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700))
                                      : Text('Esqueceu a senha?', style: TextStyle(color: Theme.of(context).primaryColor)),
                                  onPressed: () => _isAuthenticated
                                      ? showDialog(
                                          context: context,
                                          builder: (_) {
                                            return AlertDialog(
                                              title: Text('Remover Conta'),
                                              content: Text('Deseja realmente remover a conta?'),
                                              actions: [
                                                TextButton(onPressed: Navigator.of(context).pop, child: Text('Cancelar')),
                                                TextButton(
                                                    onPressed: () => _handleRemoveAccount(ref),
                                                    child: removingAccount
                                                        ? SizedBox(
                                                            height: 15,
                                                            child: const CircularProgressIndicator(
                                                              strokeWidth: 3,
                                                              color: Colors.white,
                                                            ))
                                                        : Text('Remover')),
                                              ],
                                            );
                                          })
                                      : _handleRecoverPassword(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ElevatedButton(
                      child: signInViewModel.busy
                          ? SizedBox(
                              height: 15,
                              child: const CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Colors.white,
                              ))
                          : Text(!ref.watch(userProvider.notifier.select((value) => value.isAuthenticated())) ? 'Entrar' : 'Sair'),
                      // elevation: 2,
                      // color: Theme.of(context).primaryColor,
                      // textColor: Theme.of(context).primaryTextTheme.headline6.color,
                      style: ButtonStyle(backgroundColor: MaterialStateProperty.all(Theme.of(context).primaryColor)),
                      onPressed: () => _handleSignInAndSignOutAsync(ref),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Future<String> _signInAsync(WidgetRef ref) async {
    final isValid = _form.currentState!.validate();
    if (!isValid) return "Algum campo está inválido";

    _form.currentState!.save();

    final result = await ref.read(sessionProvider.notifier).signInAsync(signInViewModel);

    return result;
  }

  Future _signOutAsync(WidgetRef ref) async {
    ref.read(sessionProvider.notifier).signOutAsync();
    _initialValues['password'] = '';
  }

  Future _handleSignInAndSignOutAsync(WidgetRef ref) async {
    final _isAuthenticated = ref.read(userProvider).isAuthenticated;

    setState(() {
      signInViewModel.busy = true;
    });

    if (!_isAuthenticated) {
      final result = await (_signInAsync(ref));
      if (result.isEmpty) {
        Navigator.pushNamed(context, CategoriesView.routeName);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(result),
        ));
      }
    } else {
      await _signOutAsync(ref);
    }

    setState(() {
      signInViewModel.busy = false;
    });
  }

  Future _handleRemoveAccount(WidgetRef ref) async {
    setState(() {
      removingAccount = true;
    });

    final _removeAsync = ref.read(userProvider.notifier).removeAsync;
    var result = await (_removeAsync());
    await _signOutAsync(ref);
    Navigator.of(context).pop();

    setState(() {
      removingAccount = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result)),
    );
  }

  void _handleRecoverPassword() {}
}
