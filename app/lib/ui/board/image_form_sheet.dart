import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';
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
  final _form = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  File? _file;
  bool _saving = false;
  String? _error;

  bool get _isUpdate => widget.image != null;

  @override
  void initState() {
    super.initState();
    final image = widget.image;
    if (image != null) {
      _nameController.text = image.name;
      _downloadCurrentImageAsync(image);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error ?? 'Aperte no quadrado para capturar a imagem',
                textAlign: TextAlign.center,
                style: TextStyle(color: _error != null ? colors.error : null, fontWeight: _error != null ? FontWeight.w700 : null),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  InkWell(
                    onTap: _saving ? null : _pickImageAsync,
                    child: Container(
                      height: 100,
                      width: 100,
                      decoration: BoxDecoration(border: Border.all(color: colors.primary)),
                      alignment: Alignment.center,
                      child: _file == null
                          ? Icon(Icons.camera_alt, color: colors.primary, semanticLabel: 'Escolher imagem')
                          : Image.file(_file!, fit: BoxFit.cover, width: 100, height: 100),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Form(
                      key: _form,
                      child: TextFormField(
                        controller: _nameController,
                        textInputAction: TextInputAction.done,
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: 'Nome da Imagem', border: OutlineInputBorder()),
                        validator: (value) => (value == null || value.trim().isEmpty) ? 'Informe um nome' : null,
                        onFieldSubmitted: (_) => _saveAsync(),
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

  /// Baixa a imagem atual para reenviá-la se o usuário só mudar o nome.
  Future<void> _downloadCurrentImageAsync(ImageItem image) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final directory = Directory('${tempDir.path}/tempDirectory');
      // Apaga downloads de edições anteriores para não acumular arquivos.
      if (directory.existsSync()) directory.deleteSync(recursive: true);
      directory.createSync(recursive: true);

      final path = '${directory.path}/${DateTime.now().microsecondsSinceEpoch}.jpg';
      final response = await Dio().download(image.url, path);
      if (response.statusCode != 200) throw StateError('HTTP ${response.statusCode}');

      if (mounted) setState(() => _file = File(path));
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível baixar a imagem atual. Escolha uma nova.');
    }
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
    final picked = await ImagePicker().pickImage(source: source, maxHeight: 200);
    if (picked == null || !mounted) return;

    setState(() {
      _file = File(picked.path);
      _error = null;
    });
  }

  Future<void> _saveAsync() async {
    if (!_form.currentState!.validate()) return;

    final file = _file;
    if (file == null) {
      setState(() => _error = 'Escolha uma imagem antes de salvar.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final name = _nameController.text.trim();
    final board = ref.read(boardProvider.notifier);

    try {
      final image = widget.image;
      if (image != null) {
        await board.updateImage(image, name: name, file: file);
      } else {
        await board.addImage(name: name, file: file);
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
