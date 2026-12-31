import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/config/environment.dart';
import 'package:saca/data/models/app_settings.dart';
import 'package:saca/providers.dart';
import 'package:saca/services/tts_service.dart';
import 'package:saca/ui/caregiver/caregiver_gate.dart';
import 'package:url_launcher/url_launcher.dart';

/// Aba "Ajustes": prancha, voz, PIN do cuidador, privacidade e créditos.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final hasPin = ref.watch(caregiverPinProvider.select((pin) => pin.value != null));

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const _SectionTitle('Prancha'),
          ListTile(
            title: const Text('Tamanho das imagens'),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SegmentedButton<TileSize>(
                segments: [for (final size in TileSize.values) ButtonSegment(value: size, label: Text(size.label))],
                selected: {settings.tileSize},
                onSelectionChanged: (selection) => notifier.update(settings.copyWith(tileSize: selection.first)),
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('Montar frases'),
            subtitle: const Text('Cada imagem tocada entra numa faixa no topo, que pode ser falada inteira.'),
            value: settings.phraseBar,
            onChanged: (value) {
              notifier.update(settings.copyWith(phraseBar: value));
              if (!value) ref.read(phraseProvider.notifier).clear();
            },
          ),
          const Divider(),
          const _SectionTitle('Voz'),
          _SliderTile(
            title: 'Velocidade',
            value: settings.speechRate,
            min: 0.2,
            max: 0.8,
            label: _describe(settings.speechRate, AppSettings.defaultSpeechRate, slower: 'Mais devagar', faster: 'Mais rápido'),
            onChanged: (value) => notifier.update(settings.copyWith(speechRate: value)),
          ),
          _SliderTile(
            title: 'Tom',
            value: settings.pitch,
            min: 0.5,
            max: 1.5,
            label: _describe(settings.pitch, AppSettings.defaultPitch, slower: 'Mais grave', faster: 'Mais agudo'),
            onChanged: (value) => notifier.update(settings.copyWith(pitch: value)),
          ),
          const _VoiceTile(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => ref.read(ttsServiceProvider).speak('Olá! Esta é a voz da prancha.'),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Testar voz'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () =>
                      notifier.update(settings.copyWith(speechRate: AppSettings.defaultSpeechRate, pitch: AppSettings.defaultPitch).withVoice(null, null)),
                  child: const Text('Restaurar padrão'),
                ),
              ],
            ),
          ),
          const Divider(),
          const _SectionTitle('Cuidador'),
          SwitchListTile(
            title: const Text('Proteger com PIN'),
            subtitle: const Text('O modo edição, os Ajustes e a Conta só abrem com o PIN.'),
            value: hasPin,
            onChanged: (value) => value ? _createPinAsync(context, ref) : ref.read(caregiverPinProvider.notifier).clearPin(),
          ),
          if (hasPin) ListTile(leading: const Icon(Icons.pin_outlined), title: const Text('Trocar PIN'), onTap: () => _createPinAsync(context, ref)),
          const Divider(),
          const _SectionTitle('Sobre'),
          if (Environment.privacyPolicyUrl.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Política de privacidade'),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => launchUrl(Uri.parse(Environment.privacyPolicyUrl), mode: LaunchMode.externalApplication),
            ),
          // A licença dos símbolos pede o crédito (veja docs/SIMBOLOS.md)
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: const Text('Símbolos da prancha'),
            subtitle: const Text('Adaptados de Mulberry Symbols, de Steve Lee, e OpenMoji. Licença CC BY-SA 4.0.'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => launchUrl(Uri.parse('https://creativecommons.org/licenses/by-sa/4.0/deed.pt-br'), mode: LaunchMode.externalApplication),
          ),
        ],
      ),
    );
  }

  static String _describe(double value, double normal, {required String slower, required String faster}) {
    if ((value - normal).abs() < 0.05) return 'Normal';
    return value < normal ? slower : faster;
  }

  static Future<void> _createPinAsync(BuildContext context, WidgetRef ref) async {
    final pin = await showCreatePinDialog(context);
    if (pin == null) return;
    await ref.read(caregiverPinProvider.notifier).setPin(pin);
    // Quem acabou de criar o PIN continua com acesso até voltar à prancha.
    ref.read(caregiverUnlockedProvider.notifier).unlock();
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PIN salvo.')));
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
    );
  }
}

class _SliderTile extends StatelessWidget {
  final String title;
  final double value;
  final double min;
  final double max;
  final String label;
  final ValueChanged<double> onChanged;

  const _SliderTile({required this.title, required this.value, required this.min, required this.max, required this.label, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text('$title: $label'),
      subtitle: Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: 10,
        label: label,
        semanticFormatterCallback: (_) => label,
        onChanged: onChanged,
      ),
    );
  }
}

class _VoiceTile extends ConsumerStatefulWidget {
  const _VoiceTile();

  @override
  ConsumerState<_VoiceTile> createState() => _VoiceTileState();
}

class _VoiceTileState extends ConsumerState<_VoiceTile> {
  late final Future<List<TtsVoice>> _voices = ref.read(ttsServiceProvider).portugueseVoices();

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    return FutureBuilder<List<TtsVoice>>(
      future: _voices,
      builder: (context, snapshot) {
        final voices = snapshot.data ?? const <TtsVoice>[];
        if (voices.isEmpty) return const SizedBox.shrink();
        final selected = voices.any((voice) => voice.name == settings.voiceName) ? settings.voiceName : null;

        return ListTile(
          title: const Text('Voz'),
          subtitle: DropdownButton<String?>(
            isExpanded: true,
            value: selected,
            items: [
              const DropdownMenuItem(value: null, child: Text('Padrão do aparelho')),
              for (final voice in voices)
                DropdownMenuItem(
                  value: voice.name,
                  child: Text('${voice.name} (${voice.locale})', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (name) {
              final locale = voices.where((voice) => voice.name == name).firstOrNull?.locale;
              ref.read(settingsProvider.notifier).update(settings.withVoice(name, locale));
            },
          ),
        );
      },
    );
  }
}
