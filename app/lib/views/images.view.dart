import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/constants/application.constants.dart';
import 'package:saca/models/image.model.dart' as Images;
import 'package:saca/providers.dart';
import 'package:saca/widgets/create_update_image.modal.dart';

enum _ImageAction { edit, remove }

class ImagesView extends ConsumerStatefulWidget {
  static final routeName = '/images';

  const ImagesView({super.key});

  @override
  _ImagesViewState createState() => _ImagesViewState();
}

class _ImagesViewState extends ConsumerState<ImagesView> {
  /// Criado uma vez (e ao recarregar), e não a cada `build`: antes a lista era
  /// buscada de novo na API a cada rebuild (teclado, rotação etc.).
  late Future<String> _loadFuture;

  @override
  void initState() {
    super.initState();
    _loadFuture = ref.read(categoryProvider.notifier).getAllAsync();
  }

  void _reload() {
    setState(() {
      _loadFuture = ref.read(categoryProvider.notifier).getAllAsync();
    });
  }

  Future<void> _refreshAsync() async {
    final error = await ref.read(categoryProvider.notifier).getAllAsync();
    if (error.isNotEmpty) _showMessage(error);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _isEditable(Images.Image image) => image.categoryId == ApplicationConstants.categorialPessoalId;

  @override
  Widget build(BuildContext context) {
    // Ao entrar ou sair, as imagens pessoais mudam: recarrega.
    ref.listen<bool>(userProvider.select((state) => state.isAuthenticated), (previous, next) {
      if (previous != next) _reload();
    });

    final isAuthenticated = ref.watch(userProvider.select((state) => state.isAuthenticated));

    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<String>(
          future: _loadFuture,
          builder: (ctx, snp) {
            if (snp.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }

            final loadError = snp.data ?? '';

            return RefreshIndicator(
              onRefresh: _refreshAsync,
              child: Consumer(builder: (context, ref, child) {
                final images = ref.watch(categoryProvider).images;

                if (images.isEmpty) {
                  return _MessageView(
                    message: loadError.isNotEmpty ? loadError : 'Nenhuma imagem para mostrar.',
                    onRetry: loadError.isNotEmpty ? _reload : null,
                  );
                }

                return GridView.builder(
                  padding: const EdgeInsets.all(10),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 1,
                    mainAxisSpacing: 20,
                    crossAxisSpacing: 1,
                  ),
                  itemCount: images.length,
                  itemBuilder: (ctx, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    // Só toque simples e toque longo: com `onDoubleTap` o toque
                    // que fala a palavra esperava ~300 ms para ser reconhecido.
                    child: GestureDetector(
                      onTap: () => ref.read(ttsProvider).speak(images[i].name),
                      onLongPress: () => _showImageActionsAsync(images[i]),
                      child: GridTile(
                        footer: LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints constraints) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 15),
                            child: Container(
                              color: Colors.white,
                              width: constraints.maxWidth,
                              child: Text(
                                images[i].name,
                                style: TextStyle(color: Colors.black),
                                textAlign: TextAlign.center,
                                softWrap: true,
                              ),
                            ),
                          ),
                        ),
                        child: Image.network(
                          images[i].url,
                          errorBuilder: (context, error, stackTrace) => const Center(child: Icon(Icons.broken_image_outlined)),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            );
          },
        ),
      ),
      floatingActionButton: isAuthenticated
          ? FloatingActionButton(
              tooltip: 'Adicionar Imagem',
              onPressed: _showBottomSheetAsync,
              backgroundColor: Theme.of(context).primaryColor,
              child: Icon(
                Icons.add,
                color: Theme.of(context).primaryTextTheme.titleLarge!.color,
              ),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  Future _showBottomSheetAsync([Images.Image? image]) async {
    return showModalBottomSheet(
      context: context,
      builder: (ctx) => image != null ? CreateUpdateImage(image: image) : CreateUpdateImage(),
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25.0))),
    );
  }

  Future _showImageActionsAsync(Images.Image image) async {
    if (!_isEditable(image)) return;

    final action = await showModalBottomSheet<_ImageAction>(
      context: context,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25.0))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(image.name, style: TextStyle(fontWeight: FontWeight.w700))),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Editar'),
              onTap: () => Navigator.of(ctx).pop(_ImageAction.edit),
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Remover', style: TextStyle(color: Colors.red)),
              onTap: () => Navigator.of(ctx).pop(_ImageAction.remove),
            ),
          ],
        ),
      ),
    );

    if (!mounted || action == null) return;
    if (action == _ImageAction.edit) await _showBottomSheetAsync(image);
    if (action == _ImageAction.remove) await _confirmRemoveAsync(image);
  }

  Future _confirmRemoveAsync(Images.Image image) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover Imagem'),
        content: Text('Tem certeza que deseja remover ${image.name}?'),
        actions: <Widget>[
          TextButton(
            child: Text(
              'Voltar',
              style: TextStyle(color: Theme.of(ctx).textTheme.titleLarge!.color),
            ),
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          TextButton(
            child: const Text('Remover', style: TextStyle(color: Colors.red)),
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final error = await ref.read(categoryProvider.notifier).removeImageAsync(image);
    _showMessage(error.isEmpty ? '${image.name} removida.' : error);
  }
}

/// Mensagem centralizada que continua rolável, para o "puxar para atualizar".
class _MessageView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const _MessageView({required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message, textAlign: TextAlign.center),
                  if (onRetry != null) ...[
                    const SizedBox(height: 16),
                    ElevatedButton(onPressed: onRetry, child: const Text('Tentar novamente')),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
