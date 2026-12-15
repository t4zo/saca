import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/board/image_actions.dart';
import 'package:saca/ui/board/image_form_sheet.dart';
import 'package:saca/ui/widgets/message_view.dart';

/// A prancha: tocar numa imagem fala o nome dela.
class BoardPage extends ConsumerWidget {
  const BoardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(boardProvider);
    final isAuthenticated = ref.watch(authProvider.select((auth) => auth.value != null));

    final Widget body;
    if (board.hasValue) {
      final images = board.value!.allImages;
      body = RefreshIndicator(
        onRefresh: () => _refreshAsync(context, ref),
        child: images.isEmpty ? const MessageView(message: 'Nenhuma imagem para mostrar.') : _ImageGrid(images: images),
      );
    } else if (board.hasError) {
      body = MessageView(
        message: AppException.messageOf(board.error!, fallback: 'Não foi possível carregar as imagens.'),
        onRetry: () => ref.invalidate(boardProvider),
      );
    } else {
      body = const Center(child: CircularProgressIndicator());
    }

    return Scaffold(
      body: SafeArea(child: body),
      floatingActionButton: isAuthenticated
          ? FloatingActionButton(tooltip: 'Adicionar Imagem', onPressed: () => showImageFormSheet(context), child: const Icon(Icons.add))
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  Future<void> _refreshAsync(BuildContext context, WidgetRef ref) async {
    try {
      ref.invalidate(boardProvider);
      await ref.read(boardProvider.future);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.messageOf(error, fallback: 'Não foi possível atualizar as imagens.'))));
    }
  }
}

class _ImageGrid extends ConsumerWidget {
  final List<ImageItem> images;

  const _ImageGrid({required this.images});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GridView.builder(
      padding: const EdgeInsets.all(10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, childAspectRatio: 1, mainAxisSpacing: 20, crossAxisSpacing: 1),
      itemCount: images.length,
      itemBuilder: (context, i) => _ImageTile(
        image: images[i],
        // Só toque simples e toque longo: com toque duplo, o toque que fala
        // esperaria ~300 ms para ser reconhecido.
        onTap: () => ref.read(ttsServiceProvider).speak(images[i].name),
        onLongPress: images[i].isEditable ? () => showImageActions(context, ref, images[i]) : null,
      ),
    );
  }
}

class _ImageTile extends StatelessWidget {
  final ImageItem image;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ImageTile({required this.image, required this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: GridTile(
          footer: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: ColoredBox(
              color: Colors.white,
              child: Text(
                image.name,
                style: const TextStyle(color: Colors.black),
                textAlign: TextAlign.center,
                softWrap: true,
              ),
            ),
          ),
          child: Image.network(image.url, errorBuilder: (context, error, stackTrace) => const Center(child: Icon(Icons.broken_image_outlined))),
        ),
      ),
    );
  }
}
