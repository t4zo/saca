import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/providers.dart';

/// PIN do cuidador (`null`: sem proteção).
///
/// Com PIN, só quem sabe o número entra no modo edição, nos Ajustes e na Conta.
/// Assim a pessoa que usa a prancha não apaga nem altera nada sem querer.
final caregiverPinProvider = AsyncNotifierProvider<CaregiverPinNotifier, String?>(CaregiverPinNotifier.new, retry: (_, _) => null);

class CaregiverPinNotifier extends AsyncNotifier<String?> {
  static final validPin = RegExp(r'^\d{4,8}$');

  @override
  Future<String?> build() async {
    try {
      return await ref.read(caregiverPinStorageProvider).readAsync();
    } catch (_) {
      return null;
    }
  }

  Future<void> setPin(String pin) async {
    if (!validPin.hasMatch(pin)) throw ArgumentError.value(pin, 'pin', 'Use de 4 a 8 números');
    await ref.read(caregiverPinStorageProvider).writeAsync(pin);
    state = AsyncData(pin);
  }

  Future<void> clearPin() async {
    await ref.read(caregiverPinStorageProvider).deleteAsync();
    state = const AsyncData(null);
  }
}

/// Se o PIN já foi digitado. Volta a bloquear ao voltar para a prancha
/// ou ao sair do modo edição.
final caregiverUnlockedProvider = NotifierProvider<CaregiverUnlockedNotifier, bool>(CaregiverUnlockedNotifier.new);

class CaregiverUnlockedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void unlock() => state = true;

  void lock() => state = false;
}
