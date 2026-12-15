import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/providers.dart';

/// Imagem da prancha, guardada em disco para aparecer também sem internet.
class BoardImage extends ConsumerWidget {
  final String url;
  final BoxFit fit;

  const BoardImage({super.key, required this.url, this.fit = BoxFit.contain});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Image(
      image: ref.watch(imageCacheServiceProvider).imageFor(url),
      fit: fit,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stackTrace) => const Center(child: Icon(Icons.broken_image_outlined)),
    );
  }
}
