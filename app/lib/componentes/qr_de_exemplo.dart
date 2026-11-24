import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Desenho de um QR, só para as telas visuais. Não é um QR que dá para ler:
/// o QR de verdade (do painel e do certificado) vem numa próxima entrega.
class QrDeExemplo extends StatelessWidget {
  const QrDeExemplo({
    super.key,
    required this.cor,
    required this.fundo,
    this.tamanho = 120,
    this.semente = 7,
  });

  final Color cor;
  final Color fundo;
  final double tamanho;

  /// Muda o desenho dos módulos do meio.
  final int semente;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(tamanho),
        painter: _PintorQr(cor: cor, fundo: fundo, semente: semente),
      ),
    );
  }
}

class _PintorQr extends CustomPainter {
  const _PintorQr({
    required this.cor,
    required this.fundo,
    required this.semente,
  });

  final Color cor;
  final Color fundo;
  final int semente;

  static const _modulos = 15;

  @override
  void paint(Canvas canvas, Size size) {
    final m = size.width / _modulos;
    final tinta = Paint()..color = cor;
    final papel = Paint()..color = fundo;

    void quadrado(int x, int y, int lado, Paint p) =>
        canvas.drawRect(Rect.fromLTWH(x * m, y * m, lado * m, lado * m), p);

    // Os três quadrados de canto que todo QR tem.
    for (final (x, y) in [(0, 0), (_modulos - 5, 0), (0, _modulos - 5)]) {
      quadrado(x, y, 5, tinta);
      quadrado(x + 1, y + 1, 3, papel);
      quadrado(x + 2, y + 2, 1, tinta);
    }

    bool noCanto(int x, int y) =>
        (x < 6 && y < 6) ||
        (x >= _modulos - 6 && y < 6) ||
        (x < 6 && y >= _modulos - 6);

    final sorteio = math.Random(semente);
    for (var y = 0; y < _modulos; y++) {
      for (var x = 0; x < _modulos; x++) {
        if (noCanto(x, y)) continue;
        if (sorteio.nextDouble() < 0.45) quadrado(x, y, 1, tinta);
      }
    }
  }

  @override
  bool shouldRepaint(_PintorQr antigo) =>
      antigo.cor != cor || antigo.fundo != fundo || antigo.semente != semente;
}
