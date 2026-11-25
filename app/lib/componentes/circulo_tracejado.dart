import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Círculo com contorno tracejado: o que ainda falta (carimbo, passo).
class CirculoTracejado extends StatelessWidget {
  const CirculoTracejado({
    super.key,
    required this.cor,
    this.preenchimento,
    this.espessura = 3,
    this.tracos,
    this.child,
  });

  final Color cor;
  final Color? preenchimento;
  final double espessura;

  /// Quantidade de traços. Padrão: um traço a cada ~10 dp de contorno.
  final int? tracos;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PintorTracejado(
        cor: cor,
        preenchimento: preenchimento,
        espessura: espessura,
        tracos: tracos,
      ),
      child: child,
    );
  }
}

class _PintorTracejado extends CustomPainter {
  const _PintorTracejado({
    required this.cor,
    required this.preenchimento,
    required this.espessura,
    required this.tracos,
  });

  final Color cor;
  final Color? preenchimento;
  final double espessura;
  final int? tracos;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero);
    final raio = size.shortestSide / 2 - espessura / 2;
    final preenchimento = this.preenchimento;
    if (preenchimento != null) {
      canvas.drawCircle(centro, raio, Paint()..color = preenchimento);
    }

    final n = tracos ?? math.max(8, (2 * math.pi * raio / 10).round());
    final passo = 2 * math.pi / n;
    final traco = Paint()
      ..color = cor
      ..style = PaintingStyle.stroke
      ..strokeWidth = espessura
      ..strokeCap = StrokeCap.butt;
    final area = Rect.fromCircle(center: centro, radius: raio);
    for (var i = 0; i < n; i++) {
      canvas.drawArc(area, i * passo - math.pi / 2, passo * 0.55, false, traco);
    }
  }

  @override
  bool shouldRepaint(_PintorTracejado antigo) =>
      antigo.cor != cor ||
      antigo.preenchimento != preenchimento ||
      antigo.espessura != espessura ||
      antigo.tracos != tracos;
}
