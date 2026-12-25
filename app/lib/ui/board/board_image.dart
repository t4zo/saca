import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/data/models/board.dart';
import 'package:saca/providers.dart';
import 'package:saca/services/image_cache_service.dart';

/// Imagem da prancha, guardada em disco para aparecer também sem internet.
///
/// Se o download falhar (sem internet, servidor de imagens fora do ar), tenta
/// de novo sozinha, com esperas crescentes, e na hora quando a prancha chega
/// atualizada da API (sinal de que a conexão voltou).
class BoardImage extends ConsumerStatefulWidget {
  /// Espera antes da primeira nova tentativa; dobra a cada falha.
  static const firstRetryDelay = Duration(seconds: 5);
  static const maxRetryDelay = Duration(minutes: 1);

  final String url;
  final BoxFit fit;

  const BoardImage({super.key, required this.url, this.fit = BoxFit.contain});

  /// Espera antes da tentativa seguinte, depois de [failures] falhas seguidas.
  static Duration retryDelay(int failures) {
    final seconds = firstRetryDelay.inSeconds * pow(2, max(0, failures - 1));
    return Duration(seconds: min(seconds.toInt(), maxRetryDelay.inSeconds));
  }

  @override
  ConsumerState<BoardImage> createState() => _BoardImageState();
}

class _BoardImageState extends ConsumerState<BoardImage> {
  /// Falhas seguidas; definem a espera antes da próxima tentativa.
  int _failures = 0;
  bool _failed = false;

  /// Muda a chave do `Image` para forçar um novo download.
  int _attempt = 0;

  /// URL com que o download atual começou. A assinatura pode mudar no meio dele.
  String? _loadingUrl;
  Timer? _retryTimer;

  @override
  void didUpdateWidget(BoardImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Só a assinatura nova da URL não troca a imagem: o download em andamento
    // continua, e a URL nova entra se ele falhar (ver [_scheduleRetry])
    if (ImageCacheService.cacheKeyOf(oldWidget.url) != ImageCacheService.cacheKeyOf(widget.url)) {
      _retryTimer?.cancel();
      _failures = 0;
      _failed = false;
      _loadingUrl = null;
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<Board>>(boardProvider, (_, next) {
      final board = next.value;
      if (_failed && !next.isLoading && board != null && !board.isFromCache) unawaited(_retry());
    });

    _loadingUrl ??= widget.url;

    return Image(
      key: ValueKey(_attempt),
      image: ref.watch(imageCacheServiceProvider).imageFor(widget.url),
      fit: widget.fit,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stackTrace) {
        _scheduleRetry();
        return const Center(child: Icon(Icons.broken_image_outlined));
      },
    );
  }

  void _scheduleRetry() {
    if (_failed) return;
    _failed = true;
    // Quem falhou foi a URL antiga (assinatura vencida): tenta a atual na hora
    final outdated = _loadingUrl != widget.url;
    _failures = outdated ? 0 : _failures + 1;
    _retryTimer = Timer(outdated ? Duration.zero : BoardImage.retryDelay(_failures), () => unawaited(_retry()));
  }

  Future<void> _retry() async {
    _retryTimer?.cancel();
    if (!mounted || !_failed) return;
    _failed = false;
    // Tira a falha do cache de imagens em memória, senão o erro volta na hora
    // em vez de baixar de novo
    await ref.read(imageCacheServiceProvider).imageFor(widget.url).evict();
    if (!mounted) return;
    setState(() {
      _attempt++;
      _loadingUrl = null;
    });
  }
}
