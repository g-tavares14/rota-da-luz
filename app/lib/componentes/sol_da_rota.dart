import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Marca da Rota da Luz: meio sol nascendo no horizonte, com raios.
/// Usada no carimbo e no certificado.
class SolDaRota extends StatelessWidget {
  const SolDaRota({super.key, required this.cor, this.largura = 44});

  final Color cor;
  final double largura;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(largura, largura * 0.62),
        painter: _PintorSol(cor),
      ),
    );
  }
}

class _PintorSol extends CustomPainter {
  const _PintorSol(this.cor);

  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    final l = size.width;
    final traco = Paint()
      ..color = cor
      ..style = PaintingStyle.stroke
      ..strokeWidth = l * 0.075
      ..strokeCap = StrokeCap.round;

    final horizonte = size.height * 0.78;
    final centro = Offset(l / 2, horizonte);
    final raio = l * 0.2;

    // Meio sol.
    canvas.drawArc(
      Rect.fromCircle(center: centro, radius: raio),
      math.pi,
      math.pi,
      false,
      traco,
    );

    // Horizonte, com um vão de cada lado do sol.
    canvas.drawLine(
      Offset(l * 0.04, horizonte),
      Offset(l * 0.16, horizonte),
      traco,
    );
    canvas.drawLine(
      Offset(l * 0.24, horizonte),
      Offset(l * 0.76, horizonte),
      traco,
    );
    canvas.drawLine(
      Offset(l * 0.84, horizonte),
      Offset(l * 0.96, horizonte),
      traco,
    );

    // Raios: em cima e nas diagonais.
    for (final angulo in [-90.0, -135.0, -45.0]) {
      final a = angulo * math.pi / 180;
      final direcao = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        centro + direcao * (raio + l * 0.12),
        centro + direcao * (raio + l * 0.24),
        traco,
      );
    }
  }

  @override
  bool shouldRepaint(_PintorSol antigo) => antigo.cor != cor;
}
