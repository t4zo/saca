import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/models/board.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/board/board_image.dart';
import 'package:saca/ui/board/image_actions.dart';
import 'package:saca/ui/board/image_form_sheet.dart';
import 'package:saca/ui/board/phrase_bar.dart';
import 'package:saca/ui/caregiver/caregiver_gate.dart';
import 'package:saca/ui/widgets/message_view.dart';

/// A prancha: tocar numa imagem fala o nome dela.
///
/// No modo edição (com PIN, se houver), os toques editam em vez de falar.
class BoardPage extends ConsumerWidget {
  const BoardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(boardProvider);
    final isAuthenticated = ref.watch(authProvider.select((auth) => auth.value != null));
    final editMode = ref.watch(editModeProvider) && isAuthenticated;
    final phraseBar = ref.watch(settingsProvider.select((settings) => settings.phraseBar));

    // Quem sai da conta sai também do modo edição.
    ref.listen<bool>(authProvider.select((auth) => auth.value != null), (_, isAuthenticated) {
      if (!isAuthenticated) ref.read(editModeProvider.notifier).set(false);
    });

    final Widget content;
    if (board.hasValue) {
      content = _BoardContent(board: board.value!, editMode: editMode, isAuthenticated: isAuthenticated);
    } else if (board.hasError) {
      content = MessageView(
        message: AppException.messageOf(board.error!, fallback: 'Não foi possível carregar as imagens.'),
        onRetry: () => ref.invalidate(boardProvider),
      );
    } else {
      content = const _LoadingGrid();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(editMode ? 'Editando a prancha' : 'Prancha'),
        actions: [
          if (isAuthenticated)
            editMode
                ? TextButton.icon(onPressed: () => _setEditMode(context, ref, false), icon: const Icon(Icons.check), label: const Text('Concluir'))
                : IconButton(tooltip: 'Editar prancha', onPressed: () => _setEditMode(context, ref, true), icon: const Icon(Icons.edit_outlined)),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (phraseBar && !editMode) const PhraseBar(),
            Expanded(child: content),
          ],
        ),
      ),
      floatingActionButton: editMode
          ? FloatingActionButton.extended(onPressed: () => showImageFormSheet(context), icon: const Icon(Icons.add), label: const Text('Adicionar imagem'))
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  static Future<void> _setEditMode(BuildContext context, WidgetRef ref, bool value) async {
    if (value) {
      if (!await ensureCaregiverAccess(context, ref)) return;
    } else {
      ref.read(caregiverUnlockedProvider.notifier).lock();
    }
    ref.read(editModeProvider.notifier).set(value);
  }
}

class _BoardContent extends ConsumerWidget {
  final Board board;
  final bool editMode;
  final bool isAuthenticated;

  const _BoardContent({required this.board, required this.editMode, required this.isAuthenticated});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = board.visibleCategories;
    var selected = ref.watch(selectedCategoryProvider);
    if (!categories.any((category) => category.id == selected)) selected = null;
    final images = board.images(categoryId: selected);

    return Column(
      children: [
        if (board.isFromCache) const _OfflineBanner(),
        if (categories.length > 1)
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              children: [
                for (final (id, name) in [(null, 'Todas'), for (final category in categories) (category.id, category.name)])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(label: Text(name), selected: selected == id, onSelected: (_) => ref.read(selectedCategoryProvider.notifier).select(id)),
                  ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _refreshAsync(context, ref),
            child: images.isEmpty
                ? MessageView(
                    message: isAuthenticated
                        ? 'Nenhuma imagem ainda. Toque em "Editar prancha" (lápis) e depois em "Adicionar imagem".'
                        : 'Nenhuma imagem para mostrar. Entre na sua conta para adicionar as suas.',
                  )
                : _ImageGrid(images: images, editMode: editMode, canEdit: isAuthenticated),
          ),
        ),
      ],
    );
  }

  Future<void> _refreshAsync(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(boardProvider.notifier).refresh();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.messageOf(error, fallback: 'Não foi possível atualizar as imagens.'))));
    }
  }
}

class _OfflineBanner extends ConsumerWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: [
            Icon(Icons.cloud_off, size: 20, color: colors.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Sem conexão: mostrando as imagens salvas no aparelho.', style: TextStyle(color: colors.onSecondaryContainer)),
            ),
            TextButton(onPressed: () => ref.read(boardProvider.notifier).refresh().catchError((_) {}), child: const Text('Atualizar')),
          ],
        ),
      ),
    );
  }
}

class _ImageGrid extends ConsumerWidget {
  final List<ImageItem> images;
  final bool editMode;

  /// Só quem entrou na conta edita as próprias imagens.
  final bool canEdit;

  const _ImageGrid({required this.images, required this.editMode, required this.canEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tileSize = ref.watch(settingsProvider.select((settings) => settings.tileSize));

    return GridView.builder(
      // Espaço no fim para o botão "Adicionar imagem" não cobrir a última linha.
      padding: EdgeInsets.fromLTRB(8, 8, 8, editMode ? 96 : 8),
      physics: const AlwaysScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: tileSize.maxExtent,
        childAspectRatio: 0.8,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: images.length,
      itemBuilder: (context, i) {
        final image = images[i];
        return _ImageTile(
          image: image,
          editMode: editMode,
          onTap: editMode ? (image.isEditable ? () => showImageActions(context, ref, image) : null) : () => _speak(ref, image),
          onLongPress: canEdit && image.isEditable && !editMode ? () => _openActionsAsync(context, ref, image) : null,
        );
      },
    );
  }

  void _speak(WidgetRef ref, ImageItem image) {
    HapticFeedback.lightImpact();
    ref.read(ttsServiceProvider).speak(image.name);
    if (ref.read(settingsProvider).phraseBar) ref.read(phraseProvider.notifier).add(image);
  }

  /// Atalho do toque longo: também passa pelo PIN do cuidador.
  Future<void> _openActionsAsync(BuildContext context, WidgetRef ref, ImageItem image) async {
    // Guardado antes: a imagem pode sumir da grade (remoção) e desmontar este widget.
    final caregiver = ref.read(caregiverUnlockedProvider.notifier);
    if (!await ensureCaregiverAccess(context, ref) || !context.mounted) return;
    await showImageActions(context, ref, image);
    caregiver.lock();
  }
}

class _ImageTile extends StatelessWidget {
  final ImageItem image;
  final bool editMode;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _ImageTile({required this.image, required this.editMode, this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dimmed = editMode && !image.isEditable;

    return Semantics(
      container: true,
      button: onTap != null,
      enabled: onTap != null,
      label: image.name,
      onTapHint: editMode ? 'editar ou remover' : 'falar',
      onLongPressHint: onLongPress != null ? 'editar ou remover' : null,
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Opacity(
        opacity: dimmed ? 0.4 : 1,
        child: Card(
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          color: colors.surfaceContainerLow,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: BoardImage(url: image.url),
                      ),
                    ),
                    // Rótulo fora da imagem, com o contraste do tema.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                      child: Text(
                        image.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: colors.onSurface, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                if (editMode && image.isEditable)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: colors.primary,
                      child: Icon(Icons.edit, size: 16, color: colors.onPrimary),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Esqueleto da grade enquanto as imagens chegam pela primeira vez.
class _LoadingGrid extends StatelessWidget {
  const _LoadingGrid();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Semantics(
      label: 'Carregando imagens',
      child: GridView.builder(
        padding: const EdgeInsets.all(8),
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 150, childAspectRatio: 0.8, mainAxisSpacing: 8, crossAxisSpacing: 8),
        itemCount: 12,
        itemBuilder: (_, _) => DecoratedBox(
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}
