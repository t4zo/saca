import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/account/account_page.dart';
import 'package:saca/ui/board/board_page.dart';
import 'package:saca/ui/caregiver/caregiver_gate.dart';
import 'package:saca/ui/settings/settings_page.dart';

/// Abas principais: a prancha, os ajustes e a conta.
///
/// Com PIN do cuidador, Ajustes e Conta pedem o PIN; voltar para a prancha
/// bloqueia de novo.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  static const _boardIndex = 0;

  int _index = _boardIndex;

  Future<void> _selectAsync(int index) async {
    if (index == _index) return;
    if (index == _boardIndex) {
      ref.read(caregiverUnlockedProvider.notifier).lock();
    } else if (_index == _boardIndex && !await ensureCaregiverAccess(context, ref)) {
      return;
    }
    if (mounted) setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    // Depois de entrar ou criar a conta, volta para a prancha.
    ref.listen<bool>(authProvider.select((auth) => auth.value != null), (previous, next) {
      if (previous == false && next) {
        ref.read(caregiverUnlockedProvider.notifier).lock();
        setState(() => _index = _boardIndex);
      }
    });

    return Scaffold(
      body: IndexedStack(index: _index, children: const [BoardPage(), SettingsPage(), AccountPage()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _selectAsync,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view), label: 'Prancha'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Ajustes'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Conta'),
        ],
      ),
    );
  }
}
