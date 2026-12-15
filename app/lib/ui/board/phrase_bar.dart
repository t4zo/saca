import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/board/board_image.dart';

/// Faixa da frase: as imagens tocadas em sequência, com botões para falar
/// a frase inteira, apagar a última e limpar.
class PhraseBar extends ConsumerWidget {
  const PhraseBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phrase = ref.watch(phraseProvider);
    final notifier = ref.read(phraseProvider.notifier);
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainer,
      child: SizedBox(
        height: 76,
        child: Row(
          children: [
            Expanded(
              child: phrase.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text('Toque nas imagens para montar uma frase', style: TextStyle(color: colors.onSurfaceVariant)),
                    )
                  : Semantics(
                      label: 'Frase: ${notifier.text}',
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        reverse: true, // Mantém visível a última imagem tocada.
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        itemCount: phrase.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 4),
                        itemBuilder: (context, i) {
                          final image = phrase[phrase.length - 1 - i];
                          return ExcludeSemantics(
                            child: SizedBox(
                              width: 60,
                              child: Column(
                                children: [
                                  Expanded(child: BoardImage(url: image.url)),
                                  Text(image.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
            IconButton(tooltip: 'Apagar a última', onPressed: phrase.isEmpty ? null : notifier.removeLast, icon: const Icon(Icons.backspace_outlined)),
            IconButton(tooltip: 'Limpar a frase', onPressed: phrase.isEmpty ? null : notifier.clear, icon: const Icon(Icons.clear)),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton.filled(
                tooltip: 'Falar a frase',
                iconSize: 32,
                onPressed: phrase.isEmpty ? null : () => ref.read(ttsServiceProvider).speak(notifier.text),
                icon: const Icon(Icons.volume_up),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
