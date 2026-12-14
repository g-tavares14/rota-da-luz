import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// O botão grande do SOS: só dispara depois de segurado por [duracao].
/// Soltar antes cancela e nada é enviado.
///
/// Enquanto o dedo está no botão, o anel pontilhado em volta vai sendo
/// preenchido e o texto conta os segundos que faltam.
class BotaoSegurar extends StatefulWidget {
  const BotaoSegurar({
    super.key,
    required this.aoCompletar,
    this.aoAtivar,
    this.duracao = const Duration(seconds: 3),
    this.tamanho = 260,
  });

  final VoidCallback aoCompletar;
  final VoidCallback? aoAtivar;
  final Duration duracao;

  /// Diâmetro total, com o anel pontilhado.
  final double tamanho;

  @override
  State<BotaoSegurar> createState() => _BotaoSegurarState();
}

class _BotaoSegurarState extends State<BotaoSegurar>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == false && _segurando) {
      _progresso.reset();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _progresso.reset();
  }

  late final AnimationController _progresso = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    duration: widget.duracao,
  )..addListener(_aoAvancar);

  bool get _segurando => _progresso.status == AnimationStatus.forward;

  void _aoAvancar() {
    if (_progresso.value >= 1 && _progresso.status != AnimationStatus.reverse) {
      HapticFeedback.heavyImpact();
      _progresso.value = 0;
      if (ModalRoute.of(context)?.isCurrent != false) widget.aoCompletar();
    }
  }

  void _comecar() {
    HapticFeedback.mediumImpact();
    _progresso.forward(from: 0);
  }

  void _soltar() {
    if (!mounted || !_segurando) return;
    // Volta rápido, para mostrar que foi cancelado.
    _progresso.animateBack(0, duration: const Duration(milliseconds: 200));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progresso.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;
    final segundos = widget.duracao.inSeconds;
    final contorno = Theme.of(context).brightness == Brightness.light
        ? CoresRota.tinta
        : CoresRota.branco;

    return Semantics(
      button: true,
      onTap: widget.aoAtivar,
      label: 'SOS. Segure por $segundos segundos para pedir ajuda',
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => _comecar(),
        onPointerMove: (evento) {
          if (mounted &&
              _segurando &&
              !(Offset.zero & Size.square(widget.tamanho)).contains(
                evento.localPosition,
              )) {
            _soltar();
          }
        },
        onPointerUp: (_) => _soltar(),
        onPointerCancel: (_) => _soltar(),
        child: AnimatedBuilder(
          animation: _progresso,
          builder: (context, _) {
            final faltam = (segundos * (1 - _progresso.value)).ceil().clamp(
              1,
              segundos,
            );
            return CustomPaint(
              painter: _AnelDeProgresso(
                progresso: _progresso.value,
                cor: contorno,
              ),
              child: SizedBox.square(
                dimension: widget.tamanho,
                child: Padding(
                  padding: EdgeInsets.all(widget.tamanho * 0.1),
                  child: AnimatedScale(
                    scale: _segurando ? 0.96 : 1,
                    duration: const Duration(milliseconds: 120),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.sos,
                        shape: BoxShape.circle,
                        border: Border.all(color: contorno, width: 6),
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'SOS',
                              style: textos.displayLarge?.copyWith(
                                color: p.textoSobreSos,
                                fontSize: widget.tamanho * 0.27,
                                height: 1,
                              ),
                            ),
                            const SizedBox(height: MedidasRota.espacoP),
                            Text(
                              _segurando
                                  ? 'Segure… $faltam s'
                                  : 'Segure $segundos s',
                              style: textos.titleLarge?.copyWith(
                                color: p.textoSobreSos,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Anel pontilhado em volta do botão; o trecho já segurado vira uma
/// linha cheia.
class _AnelDeProgresso extends CustomPainter {
  _AnelDeProgresso({required this.progresso, required this.cor});

  final double progresso;
  final Color cor;

  static const _pontos = 64;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero);
    final raio = size.shortestSide / 2 - 4;
    final pincel = Paint()
      ..color = cor
      ..strokeCap = StrokeCap.round;

    // Pontinhos no trecho que ainda falta.
    pincel.style = PaintingStyle.fill;
    for (var i = 0; i < _pontos; i++) {
      final fracao = i / _pontos;
      if (fracao < progresso) continue;
      final angulo = -math.pi / 2 + fracao * 2 * math.pi;
      canvas.drawCircle(
        centro + Offset(math.cos(angulo), math.sin(angulo)) * raio,
        2.5,
        pincel,
      );
    }

    // Trecho preenchido.
    if (progresso > 0) {
      pincel
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8;
      canvas.drawArc(
        Rect.fromCircle(center: centro, radius: raio),
        -math.pi / 2,
        progresso * 2 * math.pi,
        false,
        pincel,
      );
    }
  }

  @override
  bool shouldRepaint(_AnelDeProgresso antigo) =>
      antigo.progresso != progresso || antigo.cor != cor;
}
