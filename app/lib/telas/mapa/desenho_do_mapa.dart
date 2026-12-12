import 'package:material_ui/material_ui.dart';

import '../../componentes/icone_de_ponto.dart';
import '../../modelos/previa_da_caminhada.dart';
import '../../tema/tema.dart';

/// Mapa de exemplo da etapa 4, desenhado à mão como no design.
///
/// Provisório: o mapa offline de verdade (PMTiles + GPX) entra numa próxima
/// entrega e substitui este desenho. Ele é feito numa tela de referência de
/// 390 × 600 e ampliado para cobrir a área disponível.
class DesenhoDoMapa extends StatelessWidget {
  const DesenhoDoMapa({
    super.key,
    this.foraDaRota = false,
    this.mostrarAgua = true,
    this.mostrarComida = true,
  });

  /// Mostra o peregrino fora da rota, com a volta até a bifurcação.
  final bool foraDaRota;
  final bool mostrarAgua;
  final bool mostrarComida;

  static const larguraDeReferencia = 390.0;
  static const alturaDeReferencia = 740.0;

  @override
  Widget build(BuildContext context) {
    final noite = Theme.of(context).brightness == Brightness.dark;
    final cores = noite ? CoresDoMapa.noite : CoresDoMapa.sol;

    return Semantics(
      label: foraDaRota
          ? 'Mapa: você está fora da rota, a 230 metros da bifurcação'
          : 'Mapa da etapa 4: você está a caminho de Redenção da Serra',
      excludeSemantics: true,
      child: ColoredBox(
        color: cores.fundo,
        child: ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: larguraDeReferencia,
              height: alturaDeReferencia,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: PintorDoMapa(
                        cores: cores,
                        foraDaRota: foraDaRota,
                      ),
                    ),
                  ),
                  ..._marcadores(context, noite),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _marcadores(BuildContext context, bool noite) {
    return [
      // Carimbo de Redenção da Serra, fim da etapa.
      if (!foraDaRota) ...[
        const _NoMapa(
          centro: Offset(231, 180),
          child: _Circulo(
            diametro: 46,
            cor: CoresRota.azulRota,
            child: Icon(Icons.approval, color: CoresRota.branco, size: 26),
          ),
        ),
        const Positioned(
          left: 137,
          top: 113,
          child: _Etiqueta(texto: 'Redenção da Serra'),
        ),
        if (mostrarComida)
          const _NoMapa(
            centro: Offset(164, 300),
            child: _SeloNoMapa(tipo: TipoDePonto.comida),
          ),
      ],
      const _NoMapa(
        centro: Offset(190, 372),
        child: _Circulo(
          diametro: 40,
          cor: CoresRota.laranja,
          child: Icon(Icons.priority_high, color: CoresRota.tinta, size: 26),
        ),
      ),
      if (!foraDaRota) ...[
        const Positioned(
          left: 217,
          top: 357,
          child: _Etiqueta(texto: 'Travessia · 2,3 km', alerta: true),
        ),
        if (mostrarAgua)
          const _NoMapa(
            centro: Offset(178, 418),
            child: _SeloNoMapa(tipo: TipoDePonto.agua),
          ),
        const Positioned(
          left: 21,
          top: 405,
          child: _Etiqueta(texto: 'Rodovia'),
        ),
        const _NoMapa(centro: Offset(150, 470), child: _Voce()),
        const Positioned(
          left: 66,
          top: 452,
          child: _Etiqueta(texto: 'Você', escura: true),
        ),
      ] else ...[
        const _NoMapa(
          centro: Offset(137, 511),
          child: _Circulo(diametro: 22, cor: CoresRota.branco),
        ),
        const Positioned(
          left: 155,
          top: 500,
          child: _Etiqueta(texto: 'Bifurcação'),
        ),
        const _NoMapa(centro: Offset(92, 431), child: _Voce()),
        const Positioned(
          left: 18,
          top: 448,
          child: _Etiqueta(texto: 'Você', escura: true),
        ),
      ],
    ];
  }
}

/// Cores do desenho do mapa no Sol e na Noite.
class CoresDoMapa {
  const CoresDoMapa({
    required this.fundo,
    required this.estrada,
    required this.agua,
    required this.margem,
    required this.rota,
    required this.contornoRota,
    required this.feito,
    required this.rodovia,
    required this.faixaRodovia,
  });

  final Color fundo;
  final Color estrada;
  final Color agua;
  final Color margem;
  final Color rota;
  final Color contornoRota;
  final Color feito;
  final Color rodovia;
  final Color faixaRodovia;

  static const sol = CoresDoMapa(
    fundo: CoresRota.papel,
    estrada: Color(0xFF8E8A80),
    agua: Color(0xFFA9CBEA),
    margem: Color(0xFF5B8DC0),
    rota: CoresRota.azulRota,
    contornoRota: CoresRota.tinta,
    feito: CoresRota.tinta,
    rodovia: CoresRota.tinta,
    faixaRodovia: CoresRota.branco,
  );

  static const noite = CoresDoMapa(
    fundo: Color(0xFF141414),
    estrada: Color(0xFF555555),
    agua: Color(0xFF1B2E45),
    margem: Color(0xFF3C5C80),
    rota: CoresRota.azulNoite,
    contornoRota: CoresRota.preto,
    feito: CoresRota.branco,
    rodovia: CoresRota.branco,
    faixaRodovia: CoresRota.preto,
  );
}

/// Desenha o fundo do mapa: represa, estradas, rodovia e a rota.
class PintorDoMapa extends CustomPainter {
  PintorDoMapa({required this.cores, required this.foraDaRota});

  final CoresDoMapa cores;
  final bool foraDaRota;

  Paint _traco(Color cor, double largura) => Paint()
    ..color = cor
    ..style = PaintingStyle.stroke
    ..strokeWidth = largura
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Caminho suave passando pelos pontos (curvas pelos pontos médios).
  Path _suave(List<Offset> pontos) {
    final caminho = Path()..moveTo(pontos.first.dx, pontos.first.dy);
    for (var i = 1; i < pontos.length - 1; i++) {
      final meio = Offset.lerp(pontos[i], pontos[i + 1], 0.5)!;
      caminho.quadraticBezierTo(pontos[i].dx, pontos[i].dy, meio.dx, meio.dy);
    }
    caminho.lineTo(pontos.last.dx, pontos.last.dy);
    return caminho;
  }

  void _tracejar(
    Canvas canvas,
    Path caminho,
    Paint tinta, {
    double traco = 12,
    double vao = 10,
  }) {
    for (final metrica in caminho.computeMetrics()) {
      var d = 0.0;
      while (d < metrica.length) {
        canvas.drawPath(metrica.extractPath(d, d + traco), tinta);
        d += traco + vao;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = cores;

    // Represa à direita.
    final represa = Path()
      ..moveTo(305, 114)
      ..lineTo(400, 120)
      ..lineTo(400, 420)
      ..cubicTo(350, 425, 290, 410, 278, 375)
      ..cubicTo(268, 340, 300, 310, 285, 280)
      ..cubicTo(270, 250, 250, 230, 270, 195)
      ..cubicTo(285, 170, 290, 140, 305, 114)
      ..close();
    canvas.drawPath(represa, Paint()..color = c.agua);
    canvas.drawPath(represa, _traco(c.margem, 2));

    // Estradas de terra.
    final estrada = _traco(c.estrada, 3);
    canvas.drawPath(
      Path()
        ..moveTo(-10, 140)
        ..quadraticBezierTo(110, 165, 210, 212),
      estrada,
    );
    canvas.drawPath(
      Path()
        ..moveTo(-10, 250)
        ..quadraticBezierTo(80, 235, 165, 280),
      estrada,
    );
    canvas.drawPath(
      Path()
        ..moveTo(-10, 545)
        ..quadraticBezierTo(70, 525, 137, 511),
      estrada,
    );

    // Rodovia: faixa escura com tracejado claro.
    final rodovia = Path()
      ..moveTo(-10, 398)
      ..lineTo(190, 372)
      ..cubicTo(240, 380, 285, 440, 300, 520)
      ..lineTo(312, 760);
    canvas.drawPath(rodovia, _traco(c.rodovia, 9)..strokeCap = StrokeCap.butt);
    _tracejar(
      canvas,
      rodovia,
      _traco(c.faixaRodovia, 3.5)..strokeCap = StrokeCap.butt,
    );

    if (!foraDaRota) {
      // Trecho já feito.
      canvas.drawPath(
        _suave(const [
          Offset(150, 470),
          Offset(128, 525),
          Offset(112, 600),
          Offset(100, 760),
        ]),
        _traco(c.feito, 6),
      );
      // Rota até Redenção da Serra.
      final rota = _suave(const [
        Offset(150, 470),
        Offset(178, 418),
        Offset(190, 372),
        Offset(172, 330),
        Offset(165, 300),
        Offset(192, 255),
        Offset(222, 220),
        Offset(231, 180),
      ]);
      canvas.drawPath(rota, _traco(c.contornoRota, 11));
      canvas.drawPath(rota, _traco(c.rota, 6));
    } else {
      // Rota certa, a partir da bifurcação.
      canvas.drawPath(
        _suave(const [
          Offset(137, 511),
          Offset(120, 560),
          Offset(110, 620),
          Offset(100, 760),
        ]),
        _traco(c.feito, 6),
      );
      final rota = _suave(const [
        Offset(137, 511),
        Offset(160, 445),
        Offset(190, 372),
        Offset(172, 330),
        Offset(165, 300),
        Offset(192, 255),
        Offset(222, 220),
        Offset(231, 180),
      ]);
      canvas.drawPath(rota, _traco(c.contornoRota, 11));
      canvas.drawPath(rota, _traco(c.rota, 6));

      // Por onde o peregrino andou fora da rota (tracejado cinza).
      _tracejar(
        canvas,
        Path()
          ..moveTo(0, 325)
          ..quadraticBezierTo(60, 345, 88, 410),
        _traco(c.estrada, 3.5),
        traco: 8,
        vao: 7,
      );
      // A volta até a bifurcação (tracejado amarelo com contorno).
      final volta = Path()
        ..moveTo(92, 431)
        ..lineTo(137, 511);
      canvas.drawPath(volta, _traco(c.contornoRota, 9));
      _tracejar(
        canvas,
        volta,
        _traco(CoresRota.amareloLuz, 5)..strokeCap = StrokeCap.butt,
        traco: 9,
        vao: 5,
      );
    }
  }

  @override
  bool shouldRepaint(PintorDoMapa antigo) =>
      antigo.foraDaRota != foraDaRota || antigo.cores != cores;
}

/// Coloca um marcador centrado num ponto do mapa de referência.
class _NoMapa extends StatelessWidget {
  const _NoMapa({required this.centro, required this.child});

  final Offset centro;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: centro.dx - 40,
      top: centro.dy - 40,
      width: 80,
      height: 80,
      child: Center(child: child),
    );
  }
}

class _Circulo extends StatelessWidget {
  const _Circulo({required this.diametro, required this.cor, this.child});

  final double diametro;
  final Color cor;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diametro,
      height: diametro,
      decoration: BoxDecoration(
        color: cor,
        shape: BoxShape.circle,
        border: Border.all(color: CoresRota.tinta, width: MedidasRota.borda),
      ),
      child: child,
    );
  }
}

/// Ponto de apoio no mapa: quadrado preto com ícone branco.
class _SeloNoMapa extends StatelessWidget {
  const _SeloNoMapa({required this.tipo});

  final TipoDePonto tipo;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: CoresRota.tinta,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CoresRota.branco, width: MedidasRota.borda),
      ),
      child: Icon(iconeDoPonto(tipo), color: CoresRota.branco, size: 22),
    );
  }
}

/// Posição do peregrino: bolinha amarela com a seta da direção.
class _Voce extends StatelessWidget {
  const _Voce();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 0,
            child: CustomPaint(
              size: const Size(16, 14),
              painter: _PintorDaSeta(),
            ),
          ),
          const Positioned(
            bottom: 4,
            child: _Circulo(diametro: 32, cor: CoresRota.amareloLuz),
          ),
        ],
      ),
    );
  }
}

class _PintorDaSeta extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final seta = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(seta, Paint()..color = CoresRota.tinta);
  }

  @override
  bool shouldRepaint(_PintorDaSeta antigo) => false;
}

/// Nome de lugar no mapa, numa caixa com contorno.
class _Etiqueta extends StatelessWidget {
  const _Etiqueta({
    required this.texto,
    this.alerta = false,
    this.escura = false,
  });

  final String texto;
  final bool alerta;
  final bool escura;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final (fundo, cor, borda) = alerta
        ? (CoresRota.laranja, CoresRota.tinta, CoresRota.tinta)
        : escura
        ? (CoresRota.tinta, CoresRota.branco, p.borda)
        : (p.superficie, p.texto, p.borda);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borda, width: MedidasRota.borda),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontFamily: TipografiaRota.familia,
          fontSize: 15,
          fontWeight: TipografiaRota.extraNegrito,
          color: cor,
          height: 1.2,
        ),
      ),
    );
  }
}
