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
  /// Falhas seguidas; muda a chave do `Image` para forçar um novo download.
  int _failures = 0;
  bool _failed = false;
  Timer? _retryTimer;

  @override
  void didUpdateWidget(BoardImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Só a assinatura nova da URL não troca a imagem: mantém a contagem de falhas
    if (ImageCacheService.cacheKeyOf(oldWidget.url) != ImageCacheService.cacheKeyOf(widget.url)) {
      _retryTimer?.cancel();
      _failures = 0;
      _failed = false;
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

    return Image(
      key: ValueKey(_failures),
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
    _retryTimer = Timer(BoardImage.retryDelay(_failures + 1), () => unawaited(_retry()));
  }

  Future<void> _retry() async {
    _retryTimer?.cancel();
    if (!mounted || !_failed) return;
    _failed = false;
    // Tira a falha do cache de imagens em memória, senão o erro volta na hora
    // em vez de baixar de novo
    await ref.read(imageCacheServiceProvider).imageFor(widget.url).evict();
    if (mounted) setState(() => _failures++);
  }
}
