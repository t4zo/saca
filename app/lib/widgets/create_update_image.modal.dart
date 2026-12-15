import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:path_provider/path_provider.dart' as syspaths;
import 'package:saca/constants/application.constants.dart';
import 'package:saca/providers.dart';
import 'package:saca/view-models/image.viewmodel.dart';
import 'package:saca/models/image.model.dart' as Images;

class CreateUpdateImage extends ConsumerStatefulWidget {
  static const routeName = '/images/create';

  final Images.Image? image;

  const CreateUpdateImage({super.key, this.image});

  @override
  _CreateUpdateImageState createState() => _CreateUpdateImageState();
}

class _CreateUpdateImageState extends ConsumerState<CreateUpdateImage> {
  final _form = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  File? _image;

  bool _loading = false;
  bool _isUpdate = false;
  String? _error;

  final _model = ImageViewModel(id: 0, categoryId: 0, name: null, file: null);

  @override
  void initState() {
    super.initState();

    if (widget.image != null) {
      _handleInitialFileConfigurationAsync();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).requestFocus(FocusNode()),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: 205,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 10),
              Text(
                _error ?? 'Aperte no quadrado para capturar a imagem',
                textAlign: TextAlign.center,
                style: _error != null
                    ? TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w700)
                    : TextStyle(
                        decoration: TextDecoration.underline,
                        decorationColor: _image == null ? Colors.red : Colors.green,
                        decorationThickness: 3,
                      ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    GestureDetector(
                      onTap: _handleImageAsync,
                      child: Container(
                        height: 100,
                        width: 100,
                        decoration: BoxDecoration(border: Border.all(width: 1, color: Theme.of(context).primaryColor)),
                        alignment: Alignment.center,
                        child: _image == null
                            ? Icon(
                                Icons.camera_alt,
                                color: Theme.of(context).primaryColor,
                              )
                            : Image.file(
                                _image!,
                                fit: BoxFit.cover,
                              ),
                      ),
                    ),
                    Form(
                      key: _form,
                      child: SizedBox(
                        width: MediaQuery.of(context).size.width * 0.5,
                        child: TextFormField(
                          controller: _nameController,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          autofocus: false,
                          decoration: InputDecoration(
                            labelText: 'Nome da Imagem',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value!.isEmpty) return 'Informe um nome';
                            return null;
                          },
                          onSaved: (value) => _model.name = value,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: SizedBox(
                  height: 40,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(8.0),
                          topRight: Radius.circular(8.0),
                        ),
                      ),
                    ),
                    // color: Theme.of(context).primaryColor,
                    // elevation: 0,
                    // materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onPressed: _loading ? null : () => _handleSaveOrUpdateAsync(ref),
                    child: _loading
                        ? SizedBox(
                            height: 10,
                            child: const CircularProgressIndicator(
                              strokeWidth: 3,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _isUpdate ? 'Atualizar' : 'Salvar',
                            style: TextStyle(color: Colors.white, fontSize: 16),
                          ),
                  ),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleInitialFileConfigurationAsync() async {
    setState(() {
      _isUpdate = true;
      _nameController.text = widget.image!.name;
      _model.name = widget.image!.name;
    });

    try {
      final tempDir = await syspaths.getTemporaryDirectory();
      final localDirectory = Directory('${tempDir.path}/tempDirectory');
      // Apaga downloads de edições anteriores para não acumular arquivos.
      if (localDirectory.existsSync()) localDirectory.deleteSync(recursive: true);
      localDirectory.createSync(recursive: true);

      final localImagePath = '${localDirectory.path}/${DateTime.now().microsecondsSinceEpoch}.jpg';
      final response = await Dio().download(widget.image!.url, localImagePath);
      if (response.statusCode != 200) throw StateError('HTTP ${response.statusCode}');

      if (!mounted) return;
      setState(() => _image = File(localImagePath));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Não foi possível baixar a imagem atual. Escolha uma nova.');
    }
  }

  Future _handleImageAsync() async {
    final imageSource = await (_chooseCaptureMethodAsync());
    if (imageSource != null) {
      final image = await _takeImageAsync(imageSource);
      if (image != null && mounted) {
        // Usa o arquivo temporário do picker direto. Antes cada foto era
        // copiada para a pasta de documentos e nunca era apagada.
        setState(() {
          _image = File(image.path);
          _error = null;
        });
      }
    }
  }

  Future<ImageSource?> _chooseCaptureMethodAsync() async {
    return await showDialog<ImageSource>(
        context: context,
        builder: (_) {
          return SimpleDialog(
            title: Text('Escolha o modo', style: TextStyle(fontSize: Theme.of(context).textTheme.titleLarge!.fontSize)),
            children: <Widget>[
              SimpleDialogOption(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 25),
                onPressed: () => Navigator.of(context).pop(ImageSource.gallery),
                child: const Text('Galeria', style: TextStyle(fontSize: 16)),
              ),
              SimpleDialogOption(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 25),
                onPressed: () => Navigator.of(context).pop(ImageSource.camera),
                child: const Text('Câmera', style: TextStyle(fontSize: 16)),
              ),
            ],
          );
        });
  }

  Future<XFile?> _takeImageAsync(ImageSource imageSource) async {
    return await ImagePicker().pickImage(
      source: imageSource,
      maxHeight: 200,
    );
  }

  Future _handleSaveOrUpdateAsync(WidgetRef ref) async {
    final isValid = _form.currentState!.validate();
    if (!isValid) return;

    if (_image == null) {
      setState(() => _error = 'Escolha uma imagem antes de salvar.');
      return;
    }

    _form.currentState!.save();

    final categoryNotifier = ref.read(categoryProvider.notifier);

    setState(() {
      _model.categoryId = ApplicationConstants.categorialPessoalId;
      _model.file = _image;
      _loading = true;
      _error = null;
    });

    String? response;
    if (_isUpdate) {
      response = await categoryNotifier.updateImageAsync(ImageViewModel(
        id: widget.image!.id,
        categoryId: _model.categoryId,
        name: _model.name,
        file: _model.file,
      ));
    } else {
      response = await categoryNotifier.addImageAsync(_model);
    }

    if (!mounted) return;

    setState(() {
      _loading = false;
    });

    if (response.isEmpty) {
      Navigator.of(context).pop();
    } else {
      // Mostra a mensagem real dentro do próprio modal. Antes o app travava
      // aqui (`_scaffoldKey` nunca era ligado a um widget).
      setState(() => _error = response);
    }
  }
}
