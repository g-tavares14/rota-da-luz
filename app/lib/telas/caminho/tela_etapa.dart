import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/atalho_de_teste.dart';
import '../../componentes/aviso_de_alerta.dart';
import '../../componentes/botao_voltar.dart';
import '../../componentes/distancia.dart';
import '../../componentes/icone_de_ponto.dart';
import '../../componentes/texto_de_trecho.dart';
import '../../modelos/previa_da_caminhada.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Detalhe de uma etapa: distância, tempo, subida, altimetria e o que tem
/// pela frente.
class TelaEtapa extends StatelessWidget {
  const TelaEtapa({super.key, required this.detalhe, this.totalDeEtapas = 7});

  final DetalheDaEtapa detalhe;
  final int totalDeEtapas;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final etapa = detalhe.etapa;
    final aviso = detalhe.aviso;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.espacoG - 4,
            MedidasRota.espacoG,
            MedidasRota.espacoG - 4,
            MedidasRota.espacoG,
          ),
          children: [
            Row(
              children: [
                const BotaoVoltar(),
                const SizedBox(width: MedidasRota.espacoM),
                Expanded(
                  child: Text(
                    'ETAPA ${etapa.numero} DE $totalDeEtapas',
                    style: tema.textTheme.labelMedium?.copyWith(fontSize: 16),
                  ),
                ),
                if (etapa.situacao == SituacaoDaEtapa.hoje) const _SeloHoje(),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoM),
            Semantics(
              header: true,
              child: TextoDeTrecho(
                origem: etapa.origem,
                destino: etapa.destino,
                estilo: tema.textTheme.headlineLarge,
              ),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Numero(
                      valor: '${etapa.km} km',
                      rotulo: 'distância',
                    ),
                  ),
                  const SizedBox(width: MedidasRota.espacoP + 2),
                  Expanded(
                    child: _Numero(
                      valor: '≈ ${detalhe.horasAPe} h',
                      rotulo: 'a pé',
                    ),
                  ),
                  const SizedBox(width: MedidasRota.espacoP + 2),
                  Expanded(
                    child: _Numero(
                      valor: '+${detalhe.subidaM} m',
                      rotulo: 'de subida',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: MedidasRota.espacoP + 4),
            _CartaoAltimetria(detalhe: detalhe),
            const SizedBox(height: MedidasRota.espacoG),
            Text(
              'À FRENTE',
              style: tema.textTheme.labelMedium?.copyWith(fontSize: 16),
            ),
            const SizedBox(height: MedidasRota.espacoP),
            for (final (i, ponto) in detalhe.aFrente.indexed) ...[
              if (i > 0) const Divider(),
              _LinhaAFrente(ponto: ponto),
            ],
            if (aviso != null) ...[
              const SizedBox(height: MedidasRota.espacoM),
              AvisoDeAlerta(texto: aviso, icone: Icons.wb_sunny_outlined),
            ],
            // A chegada abre sozinha ao entrar em Aparecida (geofence, numa
            // próxima entrega). Até lá, no app de teste dá para simular.
            if (etapa.numero == totalDeEtapas) ...[
              const SizedBox(height: MedidasRota.espacoG),
              AtalhoDeTeste(
                rotulo: 'simular chegada a ${etapa.destino}',
                aoTocar: () => context.go(Rotas.chegada),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SeloHoje extends StatelessWidget {
  const _SeloHoje();

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: MedidasRota.espacoM,
        vertical: 6,
      ),
      decoration: ShapeDecoration(
        color: p.destaque,
        shape: const StadiumBorder(
          side: BorderSide(color: CoresRota.tinta, width: MedidasRota.borda),
        ),
      ),
      child: Text(
        'Hoje',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: p.textoSobreDestaque,
          fontWeight: TipografiaRota.extraNegrito,
        ),
      ),
    );
  }
}

/// Caixa com um número grande e o que ele é, ex.: "27 km / distância".
class _Numero extends StatelessWidget {
  const _Numero({required this.valor, required this.rotulo});

  final String valor;
  final String rotulo;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    return Semantics(
      label: '$valor $rotulo',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          MedidasRota.espacoM + 2,
          MedidasRota.espacoP + 4,
          MedidasRota.espacoP,
          MedidasRota.espacoM,
        ),
        decoration: BoxDecoration(
          color: p.superficie,
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          border: Border.all(color: p.borda, width: MedidasRota.borda),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor, style: tema.textTheme.headlineSmall),
            ),
            Text(
              rotulo,
              style: tema.textTheme.titleSmall?.copyWith(fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartaoAltimetria extends StatelessWidget {
  const _CartaoAltimetria({required this.detalhe});

  final DetalheDaEtapa detalhe;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final estiloEixo = tema.textTheme.titleSmall;
    final voceKm = detalhe.voceKm;
    final km = detalhe.etapa.km;

    return Semantics(
      label:
          'Altimetria de ${detalhe.altitudeMinM} a ${detalhe.altitudeMaxM} '
          'metros${voceKm != null ? ', você está no km ${formatarKm(voceKm, comUnidade: false)}' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          MedidasRota.espacoM - 2,
          MedidasRota.espacoM - 2,
          MedidasRota.espacoM - 2,
          MedidasRota.espacoM - 2,
        ),
        decoration: BoxDecoration(
          color: p.superficie,
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          border: Border.all(color: p.borda, width: MedidasRota.borda),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Altimetria', style: tema.textTheme.titleSmall),
                ),
                Text(
                  '${detalhe.altitudeMinM} a ${detalhe.altitudeMaxM} m',
                  style: estiloEixo,
                ),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoP),
            SizedBox(
              height: 92,
              width: double.infinity,
              child: CustomPaint(
                painter: PintorDeAltimetria(
                  perfil: detalhe.perfil,
                  posicao: voceKm == null ? null : voceKm / km,
                  preenchimento: p.destaque,
                  linha: p.texto,
                  marcador: p.texto,
                  fundoMarcador: p.superficie,
                ),
              ),
            ),
            const SizedBox(height: MedidasRota.espacoP + 4),
            Row(
              children: [
                Text('km 0', style: estiloEixo),
                Expanded(
                  child: Text(
                    voceKm == null
                        ? ''
                        : 'você · km ${formatarKm(voceKm, comUnidade: false)}',
                    textAlign: TextAlign.center,
                    style: estiloEixo,
                  ),
                ),
                Text('km $km', style: estiloEixo),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Desenha o perfil de altitude da etapa, com a posição do peregrino.
class PintorDeAltimetria extends CustomPainter {
  PintorDeAltimetria({
    required this.perfil,
    required this.posicao,
    required this.preenchimento,
    required this.linha,
    required this.marcador,
    required this.fundoMarcador,
  });

  final List<double> perfil;

  /// De 0 a 1, ou null se o peregrino não está nesta etapa.
  final double? posicao;
  final Color preenchimento;
  final Color linha;
  final Color marcador;
  final Color fundoMarcador;

  @override
  void paint(Canvas canvas, Size size) {
    if (perfil.length < 2) return;
    final minimo = perfil.reduce((a, b) => a < b ? a : b);
    final maximo = perfil.reduce((a, b) => a > b ? a : b);
    final faixa = (maximo - minimo) == 0 ? 1 : maximo - minimo;
    const folgaTopo = 10.0;
    final altura = size.height - folgaTopo;

    double yDe(double alt) =>
        folgaTopo + altura * (1 - (alt - minimo) / faixa) * 0.85;
    Offset ponto(int i) =>
        Offset(size.width * i / (perfil.length - 1), yDe(perfil[i]));

    final contorno = Path()..moveTo(0, yDe(perfil.first));
    for (var i = 1; i < perfil.length; i++) {
      final o = ponto(i);
      contorno.lineTo(o.dx, o.dy);
    }
    final area = Path.from(contorno)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(area, Paint()..color = preenchimento);
    canvas.drawPath(
      contorno,
      Paint()
        ..color = linha
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      Paint()
        ..color = linha
        ..strokeWidth = 2,
    );

    final posicao = this.posicao;
    if (posicao == null) return;
    final x = size.width * posicao.clamp(0, 1);
    final indice = posicao * (perfil.length - 1);
    final antes = indice.floor().clamp(0, perfil.length - 1);
    final depois = indice.ceil().clamp(0, perfil.length - 1);
    final t = indice - antes;
    final y = yDe(perfil[antes] + (perfil[depois] - perfil[antes]) * t);

    final tracejado = Paint()
      ..color = marcador
      ..strokeWidth = 2.5;
    for (var yy = y + 8; yy < size.height; yy += 8) {
      canvas.drawLine(Offset(x, yy), Offset(x, yy + 4), tracejado);
    }
    canvas.drawCircle(Offset(x, y), 9, Paint()..color = fundoMarcador);
    canvas.drawCircle(Offset(x, y), 6.5, Paint()..color = marcador);
  }

  @override
  bool shouldRepaint(PintorDeAltimetria antigo) =>
      antigo.perfil != perfil ||
      antigo.posicao != posicao ||
      antigo.preenchimento != preenchimento ||
      antigo.linha != linha;
}

/// Linha da lista "À frente": "km 15,8 · ícone · Água · bica pública".
class _LinhaAFrente extends StatelessWidget {
  const _LinhaAFrente({required this.ponto});

  final PontoAFrente ponto;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final km = 'km ${formatarKm(ponto.km, comUnidade: false)}';

    final Widget icone = switch (ponto.tipo) {
      // Perigo: círculo laranja com "!" (o texto ao lado diz o que é).
      TipoDePonto.perigo => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: CoresRota.laranja,
          shape: BoxShape.circle,
          border: Border.all(color: CoresRota.tinta, width: 2),
        ),
        child: const Icon(
          Icons.priority_high,
          size: 20,
          color: CoresRota.tinta,
        ),
      ),
      TipoDePonto.carimbo => Icon(
        iconeDoPonto(ponto.tipo),
        size: 30,
        color: p.link,
      ),
      _ => Icon(iconeDoPonto(ponto.tipo), size: 30),
    };

    return Semantics(
      label: '$km: ${ponto.texto}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: MedidasRota.espacoP - 2,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 84,
                child: Text(
                  km,
                  style: TipografiaRota.mono.copyWith(
                    fontSize: 16,
                    color: p.texto,
                  ),
                ),
              ),
              SizedBox(width: 44, child: Center(child: icone)),
              const SizedBox(width: MedidasRota.espacoP + 2),
              Expanded(
                child: Text(
                  ponto.texto,
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: tema.textTheme.titleSmall?.fontWeight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
