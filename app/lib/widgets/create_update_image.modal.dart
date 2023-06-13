import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart' as syspaths;
import 'package:saca/constants/application.constants.dart';
import 'package:saca/providers.dart';
import 'package:saca/view-models/image.viewmodel.dart';
import 'package:saca/models/image.model.dart' as Images;
import 'package:uuid/uuid.dart';

class CreateUpdateImage extends ConsumerStatefulWidget {
  static const routeName = '/images/create';

  final Images.Image? image;

  CreateUpdateImage({this.image});

  @override
  _CreateUpdateImageState createState() => _CreateUpdateImageState();
}

class _CreateUpdateImageState extends ConsumerState<CreateUpdateImage> {
  final _scaffoldKey = GlobalKey<ScaffoldMessengerState>();
  final _form = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  File? _image;

  bool _loading = false;
  bool _isUpdate = false;

  var _model = ImageViewModel(id: 0, categoryId: 0, name: null, file: null);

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
        child: Container(
          height: 205,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 10),
              Text(
                'Aperte no quadrado para capturar a imagem',
                style: TextStyle(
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
                      child: Container(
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
              Container(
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
                    // color: Theme.of(context).primaryColor,
                    // elevation: 0,
                    // materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onPressed: () => _handleSaveOrUpdateAsync(ref),
                  ),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  void _handleInitialFileConfigurationAsync() async {
    final tempDir = await syspaths.getTemporaryDirectory();
    final localDirectoryPath = '${tempDir.path}/tempDirectory';
    final localImagePath = '$localDirectoryPath/${Uuid().v4()}.jpg';

    resetDirectory(localDirectoryPath);
    downloadFileAsync(localImagePath);
  }

  void downloadFileAsync(String localImagePath) async {
    final localFile = File(localImagePath);

    final response = await Dio().download(widget.image!.url, localImagePath);

    if (response.statusCode != 200) return;

    setState(() {
      _isUpdate = true;
      _nameController.text = widget.image!.name;
      _model.name = widget.image!.name;
      _image = localFile;
    });
  }

  void resetDirectory(localDirectoryPath) {
    final localDirectory = Directory(localDirectoryPath);
    if (localDirectory.existsSync()) {
      localDirectory.deleteSync(recursive: true);
    }
    localDirectory.createSync();
  }

  Future _handleImageAsync() async {
    final imageSource = await (_chooseCaptureMethodAsync());
    if (imageSource != null) {
      final image = await _takeImageAsync(imageSource);
      if (image != null) {
        await _saveLocalImageAsync(image);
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
                child: const Text('Galeria', style: TextStyle(fontSize: 16)),
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 25),
                onPressed: () => Navigator.of(context).pop(ImageSource.gallery),
              ),
              SimpleDialogOption(
                child: const Text('Câmera', style: TextStyle(fontSize: 16)),
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 25),
                onPressed: () => Navigator.of(context).pop(ImageSource.camera),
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

  Future _saveLocalImageAsync(XFile image) async {
    final appDir = await syspaths.getApplicationDocumentsDirectory();
    final fileName = path.basename(image.path);

    final savedImage = await File(image.path).copy('${appDir.path}/$fileName');

    setState(() {
      _image = savedImage;
    });
  }

  Future _handleSaveOrUpdateAsync(WidgetRef ref) async {
    final isValid = _form.currentState!.validate();
    if (!isValid) return;

    if (_image == null) return;

    _form.currentState!.save();

    final _categoryNotifier = ref.read(categoryProvider.notifier);

    setState(() {
      _model.categoryId = ApplicationConstants.categorialPessoalId;
      _model.file = _image;
      _loading = true;
    });

    String? response;
    if (_isUpdate) {
      response = await _categoryNotifier.updateImageAsync(ImageViewModel(
        id: widget.image!.id,
        categoryId: _model.categoryId,
        name: _model.name,
        file: _model.file,
      ));
    } else {
      response = await _categoryNotifier.addImageAsync(_model);
    }

    setState(() {
      _loading = false;
    });

    if (response.isEmpty) {
      Navigator.of(context).pop();
    } else {
      _scaffoldKey.currentState!.showSnackBar(SnackBar(
        content: Text("Categoria não encontrada"),
      ));
    }
  }
}
