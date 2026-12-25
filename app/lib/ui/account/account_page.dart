import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/data/models/user.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/account/change_password_page.dart';
import 'package:saca/ui/account/remove_account_dialog.dart';
import 'package:saca/ui/account/sign_in_form.dart';
import 'package:saca/ui/account/sign_up_form.dart';
import 'package:saca/ui/widgets/fill_scroll_view.dart';
import 'package:saca/ui/widgets/saca_logo.dart';

/// Aba "Conta": entrar ou criar conta; logado, sair, trocar a
/// senha ou remover a conta.
class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider.select((auth) => auth.value));

    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          // Só fecha o teclado: não é um botão para o TalkBack/VoiceOver.
          excludeFromSemantics: true,
          // Logado, o conteúdo é curto e ocupa a tela (botões embaixo);
          // os formulários só rolam quando não cabem.
          child: user == null
              ? const SingleChildScrollView(padding: EdgeInsets.symmetric(horizontal: 32), child: _SignedOutView())
              : FillScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: _SignedInView(user: user),
                  ),
                ),
        ),
      ),
    );
  }
}

enum _Mode { signIn, signUp }

class _SignedOutView extends StatefulWidget {
  const _SignedOutView();

  @override
  State<_SignedOutView> createState() => _SignedOutViewState();
}

class _SignedOutViewState extends State<_SignedOutView> {
  _Mode _mode = _Mode.signIn;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SacaLogo(),
        SegmentedButton<_Mode>(
          segments: const [
            ButtonSegment(value: _Mode.signIn, label: Text('Entrar')),
            ButtonSegment(value: _Mode.signUp, label: Text('Criar conta')),
          ],
          selected: {_mode},
          onSelectionChanged: (selection) => setState(() => _mode = selection.first),
        ),
        const SizedBox(height: 24),
        _mode == _Mode.signIn ? const SignInForm() : const SignUpForm(),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _SignedInView extends ConsumerWidget {
  final User user;

  const _SignedInView({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        const SacaLogo(),
        Text('Olá, ${user.username}', style: textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(user.email, style: textTheme.bodyMedium, textAlign: TextAlign.center),
        const Spacer(),
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: () => ref.read(authProvider.notifier).signOut(), child: const Text('Sair')),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(onPressed: () => ChangePasswordPage.open(context), child: const Text('Trocar senha')),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => _confirmRemoveAccountAsync(context, ref),
          child: Text(
            'Remover conta',
            style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _confirmRemoveAccountAsync(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await showDialog<String>(context: context, barrierDismissible: false, builder: (_) => const RemoveAccountDialog());

    // `null`: cancelado. Vazio: removida (a sessão já foi encerrada).
    if (error == null) return;
    messenger.showSnackBar(SnackBar(content: Text(error.isEmpty ? 'Conta removida com sucesso.' : error)));
  }
}
