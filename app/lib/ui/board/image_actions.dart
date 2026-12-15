import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/board/image_form_sheet.dart';

enum _ImageAction { edit, remove }

/// Menu do toque longo numa imagem editável: editar ou remover.
Future<void> showImageActions(BuildContext context, WidgetRef ref, ImageItem image) async {
  final action = await showModalBottomSheet<_ImageAction>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(image.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          ListTile(leading: const Icon(Icons.edit), title: const Text('Editar'), onTap: () => Navigator.of(sheetContext).pop(_ImageAction.edit)),
          ListTile(
            leading: Icon(Icons.delete, color: Theme.of(sheetContext).colorScheme.error),
            title: Text('Remover', style: TextStyle(color: Theme.of(sheetContext).colorScheme.error)),
            onTap: () => Navigator.of(sheetContext).pop(_ImageAction.remove),
          ),
        ],
      ),
    ),
  );

  if (!context.mounted || action == null) return;

  switch (action) {
    case _ImageAction.edit:
      await showImageFormSheet(context, image: image);
    case _ImageAction.remove:
      await _confirmRemoveAsync(context, ref, image);
  }
}

Future<void> _confirmRemoveAsync(BuildContext context, WidgetRef ref, ImageItem image) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Remover Imagem'),
      content: Text('Tem certeza que deseja remover ${image.name}?'),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Voltar')),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text('Remover', style: TextStyle(color: Theme.of(dialogContext).colorScheme.error)),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(boardProvider.notifier).removeImage(image);
    messenger.showSnackBar(SnackBar(content: Text('${image.name} removida.')));
  } catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(AppException.messageOf(error, fallback: 'Não foi possível remover a imagem.'))));
  }
}
