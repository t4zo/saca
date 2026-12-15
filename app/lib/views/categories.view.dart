import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/constants/application.constants.dart';
import 'package:saca/models/image.model.dart' as Images;
import 'package:saca/providers.dart';

import 'package:saca/widgets/create_update_image.modal.dart';

class CategoriesView extends ConsumerStatefulWidget {
  static final routeName = '/categories';

  const CategoriesView({super.key});

  @override
  _CategoriesViewState createState() => _CategoriesViewState();
}

class _CategoriesViewState extends ConsumerState<CategoriesView> {
  @override
  Widget build(BuildContext context) {
    final ttsService = ref.watch(ttsProvider);

    return Scaffold(
      body: SafeArea(
        child: FutureBuilder(
            future: ref.read(categoryProvider.notifier).getAllAsync(),
            builder: (BuildContext ctx, snp) {
              if (snp.connectionState != ConnectionState.done) {
                return SizedBox(
                  height: MediaQuery.of(context).size.height,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return RefreshIndicator(
                  onRefresh: ref.read(categoryProvider.notifier).getAllAsync,
                  child: SingleChildScrollView(
                    child: Consumer(
                      builder: (context, ref, child) {
                        final categoriesViewModel = ref.watch(categoryProvider).categoriesViewModel;
                        return ExpansionPanelList(
                          expandedHeaderPadding: const EdgeInsets.all(0),
                          expansionCallback: (index, isExpanded) => ref.read(categoryProvider.notifier).toggleExpanded(index, isExpanded),
                          children: categoriesViewModel
                              .map<ExpansionPanel>(
                                (category) => ExpansionPanel(
                                  headerBuilder: (context, isExpanded) => ListTile(title: Text(category.name)),
                                  canTapOnHeader: true,
                                  isExpanded: category.isExpanded,
                                  body: Wrap(
                                    direction: Axis.horizontal,
                                    alignment: WrapAlignment.spaceEvenly,
                                    spacing: 20,
                                    runSpacing: 20,
                                    children: category.images
                                        .map(
                                          (image) => Padding(
                                            padding: const EdgeInsets.symmetric(vertical: 16),
                                            child: GestureDetector(
                                              onLongPress: () => _handleLongPressAsync(ref, image),
                                              onTap: () async => await ttsService.speak(image.name),
                                              onDoubleTap: () => _showBottomSheetAsync(image),
                                              child: Column(
                                                children: <Widget>[Image.network(image.url), Text(image.name)],
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ),
                              )
                              .toList(),
                        );
                      },
                    ),
                  ));
            }),
      ),
      floatingActionButton: ref.read(userProvider.notifier).isAuthenticated()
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
    if (image != null && image.categoryId != ApplicationConstants.categorialPessoalId) return;

    return showModalBottomSheet(
      context: context,
      builder: (ctx) => image != null ? CreateUpdateImage(image: image) : CreateUpdateImage(),
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25.0))),
    );
  }

  Future _handleLongPressAsync(WidgetRef ref, Images.Image image) async {
    if (image.categoryId != ApplicationConstants.categorialPessoalId) return;

    await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Remover Imagem'),
              content: Text('Tem certeza que deseja remover ${image.name}?'),
              actions: <Widget>[
                TextButton(
                  child: Text(
                    'Voltar',
                    style: TextStyle(color: Theme.of(context).textTheme.titleLarge!.color),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                TextButton(
                    child: const Text(
                      'Remover',
                      style: TextStyle(color: Colors.red),
                    ),
                    onPressed: () async {
                      await ref.read(categoryProvider.notifier).removeImageAsync(image);
                      Navigator.of(context).pop();
                    })
              ],
            ));
  }
}
