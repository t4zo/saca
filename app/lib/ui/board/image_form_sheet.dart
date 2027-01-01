import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/data/repositories/image_repository.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/board/board_image.dart';
import 'package:saca/ui/widgets/button_progress.dart';

/// Abre o formulário para adicionar uma imagem ou, com [image], editá-la.
Future<void> showImageFormSheet(BuildContext context, {ImageItem? image}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ImageFormSheet(image: image),
  );
}

class ImageFormSheet extends ConsumerStatefulWidget {
  final ImageItem? image;

  const ImageFormSheet({super.key, this.image});

  @override
  ConsumerState<ImageFormSheet> createState() => _ImageFormSheetState();
}

class _ImageFormSheetState extends ConsumerState<ImageFormSheet> {
  static const _previewSize = 100.0;

  final _form = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  /// Arquivo escolhido agora. Na edição, `null` mantém a imagem atual: ela
  /// não é baixada nem reenviada.
  File? _file;

  /// Fixas enquanto o formulário está aberto, mesmo que a prancha atualize.
  late final List<Category> _categories;
  late int _categoryId;

  bool _saving = false;
  String? _error;

  bool get _isUpdate => widget.image != null;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.image?.name ?? '';

    final board = ref.read(boardProvider).value;
    final categories = board?.categories ?? const <Category>[];
    _categories = [
      // A prancha embutida, da primeira abertura sem internet, não tem esta
      if (!categories.any((category) => category.id == ImageItem.personalCategoryId))
        const Category(id: ImageItem.personalCategoryId, name: 'Pessoal', images: []),
      ...categories,
    ];

    // Imagem nova: a categoria do filtro aberto na prancha ou, com "Todas", "Pessoal"
    _categoryId = widget.image?.categoryId ?? board?.openFilter(ref.read(selectedCategoryProvider)) ?? ImageItem.personalCategoryId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hint = _isUpdate ? 'Aperte na imagem para trocá-la' : 'Aperte no quadrado para capturar a imagem';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        // Na horizontal, com o teclado aberto, o formulário não cabe inteiro
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error ?? hint,
                textAlign: TextAlign.center,
                style: TextStyle(color: _error != null ? colors.error : null, fontWeight: _error != null ? FontWeight.w700 : null),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Semantics(
                    button: true,
                    label: _isUpdate ? 'Trocar imagem' : 'Escolher imagem',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: _saving ? null : _pickImageAsync,
                      child: Container(
                        height: _previewSize,
                        width: _previewSize,
                        decoration: BoxDecoration(border: Border.all(color: colors.primary)),
                        alignment: Alignment.center,
                        child: _preview(colors),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Form(
                      key: _form,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _nameController,
                            textInputAction: TextInputAction.done,
                            autocorrect: false,
                            // Mesmo limite da API, que cortaria o excesso
                            inputFormatters: [LengthLimitingTextInputFormatter(ImageRepository.maxNameLength)],
                            decoration: const InputDecoration(labelText: 'Nome da Imagem', border: OutlineInputBorder()),
                            validator: (value) => (value == null || value.trim().isEmpty) ? 'Informe um nome' : null,
                            onFieldSubmitted: (_) => _saveAsync(),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<int>(
                            initialValue: _categoryId,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Categoria', border: OutlineInputBorder()),
                            items: [for (final category in _categories) DropdownMenuItem(value: category.id, child: Text(category.name))],
                            onChanged: _saving ? null : (value) => setState(() => _categoryId = value!),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(onPressed: _saving ? null : _saveAsync, child: _saving ? const ButtonProgress() : Text(_isUpdate ? 'Atualizar' : 'Salvar')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _preview(ColorScheme colors) {
    final file = _file;
    if (file != null) return Image.file(file, fit: BoxFit.cover, width: _previewSize, height: _previewSize);

    // Edição: a imagem atual, do cache do aparelho (funciona sem internet)
    final image = widget.image;
    if (image != null) {
      return SizedBox.square(
        dimension: _previewSize,
        child: BoardImage(url: image.url, fit: BoxFit.cover),
      );
    }

    return Icon(Icons.camera_alt, color: colors.primary);
  }

  Future<void> _pickImageAsync() async {
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Escolha o modo'),
        children: [
          SimpleDialogOption(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 25),
            onPressed: () => Navigator.of(dialogContext).pop(ImageSource.gallery),
            child: const Text('Galeria', style: TextStyle(fontSize: 16)),
          ),
          SimpleDialogOption(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 25),
            onPressed: () => Navigator.of(dialogContext).pop(ImageSource.camera),
            child: const Text('Câmera', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
    if (source == null) return;

    // Usa o arquivo temporário do picker direto, sem copiar para documentos.
    // Pede o dobro do tamanho final: o Android reduz sem suavizar, e a API faz a
    // última redução com mais qualidade. Pedir um tamanho também faz o Android
    // converter formatos que a API não aceita (HEIC); o iPhone sempre converte.
    const maxSize = ImageRepository.maxImageSize * 2.0;
    try {
      final picked = await ImagePicker().pickImage(source: source, maxWidth: maxSize, maxHeight: maxSize);
      if (picked == null || !mounted) return;

      setState(() {
        _file = File(picked.path);
        _error = null;
      });
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = _pickErrorMessage(error.code));
    }
  }

  static String _pickErrorMessage(String code) => switch (code) {
    'camera_access_denied' ||
    'camera_access_restricted' => 'O SACA está sem permissão para usar a câmera. Libere nos ajustes do aparelho ou escolha uma foto da galeria.',
    'no_available_camera' => 'Não há câmera disponível neste aparelho. Escolha uma foto da galeria.',
    'photo_access_denied' || 'photo_access_restricted' => 'O SACA está sem permissão para ver suas fotos. Libere nos ajustes do aparelho.',
    _ => 'Não foi possível usar esta imagem. Tente novamente.',
  };

  Future<void> _saveAsync() async {
    if (!_form.currentState!.validate()) return;

    final image = widget.image;
    final file = _file;
    final name = _nameController.text.trim();
    final categoryChanged = image != null && image.categoryId != _categoryId;

    if (image == null && file == null) {
      setState(() => _error = 'Escolha uma imagem antes de salvar.');
      return;
    }

    // Nada mudou: não há o que enviar
    if (image != null && file == null && name == image.name && !categoryChanged) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final board = ref.read(boardProvider.notifier);

    try {
      if (image != null) {
        await board.updateImage(image, name: name, file: file, categoryId: categoryChanged ? _categoryId : null);
      } else {
        await board.addImage(name: name, file: file!, categoryId: _categoryId);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = AppException.messageOf(error, fallback: 'Não foi possível salvar a imagem.');
      });
    }
  }
}
