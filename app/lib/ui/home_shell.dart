import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/account/account_page.dart';
import 'package:saca/ui/board/board_page.dart';

/// Abas principais: a prancha e a conta.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    // Depois de entrar ou criar a conta, volta para a prancha.
    ref.listen<bool>(authProvider.select((auth) => auth.value != null), (previous, next) {
      if (previous == false && next) setState(() => _index = 0);
    });

    return Scaffold(
      body: IndexedStack(index: _index, children: const [BoardPage(), AccountPage()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view), label: 'Prancha'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Conta'),
        ],
      ),
    );
  }
}
