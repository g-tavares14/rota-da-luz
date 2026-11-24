import 'package:material_ui/material_ui.dart';

import '../dados/passaporte_exemplo.dart';
import '../tema/tema.dart';
import 'circulo_tracejado.dart';
import 'sol_da_rota.dart';

/// Inclinação leve dos carimbos, como um carimbo de borracha.
const _inclinacao = -0.07;

/// Anel duplo azul dos carimbos recebidos.
class _AnelDuplo extends StatelessWidget {
  const _AnelDuplo({
    required this.cor,
    required this.externo,
    required this.interno,
    required this.vao,
    required this.child,
  });

  final Color cor;
  final double externo;
  final double interno;
  final double vao;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: cor, width: externo),
      ),
      child: Padding(
        // O padding conta a partir da beirada, então soma a borda de fora.
        padding: EdgeInsets.all(externo + vao),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: cor, width: interno),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Um carimbo da grade do passaporte.
///
/// - Recebido: anel duplo azul com a cidade e a data. Se ainda não foi
///   enviado, ganha um relógio no canto.
/// - Próximo: amarelo com contorno tracejado e "próximo".
/// - Falta: só o contorno tracejado com o nome da cidade.
class SeloDeCarimbo extends StatelessWidget {
  const SeloDeCarimbo({super.key, required this.carimbo, this.aoTocar});

  final Carimbo carimbo;
  final VoidCallback? aoTocar;

  String get _descricao {
    final c = carimbo;
    return switch (c.situacao) {
      SituacaoDoCarimbo.recebido =>
        '${c.cidade}, carimbado em ${diaEMes(c.quando!)}'
            '${c.guardadoNoCelular ? ', guardado no celular' : ''}',
      SituacaoDoCarimbo.proximo => '${c.cidade}, próximo carimbo',
      SituacaoDoCarimbo.falta =>
        '${c.cidade}, ${c.chegada ? 'chegada, ' : ''}ainda não carimbado',
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final c = carimbo;
    final nome = c.rotuloNoSelo ?? c.cidade;

    // O nome já vem quebrado em linhas (rotuloNoSelo) e só diminui se não
    // couber (ex.: letra grande do celular).
    Widget texto(Color cor, {String? linhaDeBaixo, bool mono = false}) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  nome,
                  textAlign: TextAlign.center,
                  style: tema.textTheme.titleSmall?.copyWith(
                    color: cor,
                    fontSize: 17,
                    fontWeight: TipografiaRota.extraNegrito,
                    height: 1.15,
                  ),
                ),
                if (linhaDeBaixo != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    linhaDeBaixo,
                    textAlign: TextAlign.center,
                    style: mono
                        ? TipografiaRota.mono.copyWith(fontSize: 17, color: cor)
                        : tema.textTheme.titleSmall?.copyWith(
                            color: cor,
                            fontSize: 17,
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final Widget selo = switch (c.situacao) {
      SituacaoDoCarimbo.recebido => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: _AnelDuplo(
              cor: p.link,
              externo: 5,
              interno: 2.5,
              vao: 4,
              child: Transform.rotate(
                angle: _inclinacao,
                child: texto(
                  p.link,
                  linhaDeBaixo: diaEMes(c.quando!),
                  mono: true,
                ),
              ),
            ),
          ),
          if (c.guardadoNoCelular)
            Positioned(
              top: -6,
              right: -6,
              child: _MarcaGuardado(cor: p.texto, fundo: p.fundo),
            ),
        ],
      ),
      SituacaoDoCarimbo.proximo => CirculoTracejado(
        cor: CoresRota.tinta,
        preenchimento: p.destaque,
        child: texto(p.textoSobreDestaque, linhaDeBaixo: 'próximo'),
      ),
      SituacaoDoCarimbo.falta => CirculoTracejado(
        cor: p.texto,
        child: texto(p.texto, linhaDeBaixo: c.chegada ? 'chegada' : null),
      ),
    };

    return Semantics(
      label: _descricao,
      button: aoTocar != null,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: aoTocar,
        behavior: HitTestBehavior.opaque,
        child: AspectRatio(aspectRatio: 1, child: selo),
      ),
    );
  }
}

/// Relógio no canto do carimbo: guardado no celular, ainda não enviado.
class _MarcaGuardado extends StatelessWidget {
  const _MarcaGuardado({required this.cor, required this.fundo});

  final Color cor;
  final Color fundo;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: cor,
        shape: BoxShape.circle,
        border: Border.all(color: fundo, width: 3),
      ),
      child: Icon(Icons.schedule, color: fundo, size: 20),
    );
  }
}

/// O carimbo grande da tela "Você ganhou o carimbo".
class SeloGrande extends StatelessWidget {
  const SeloGrande({super.key, required this.carimbo, this.diametro = 250});

  final Carimbo carimbo;
  final double diametro;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final quando = carimbo.quando;

    return Semantics(
      image: true,
      label:
          'Carimbo Rota da Luz, ${carimbo.cidade}'
          '${quando != null ? ', ${dataDoCarimbo(quando)}' : ''}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: diametro,
        child: _AnelDuplo(
          cor: p.link,
          externo: 8,
          interno: 3,
          vao: 10,
          child: Transform.rotate(
            angle: _inclinacao,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SolDaRota(cor: p.link, largura: 48),
                    const SizedBox(height: 6),
                    Text(
                      'ROTA DA LUZ',
                      style: tema.textTheme.labelMedium?.copyWith(
                        color: p.link,
                        fontSize: 15,
                        letterSpacing: 3,
                      ),
                    ),
                    Text(
                      carimbo.cidade,
                      style: tema.textTheme.headlineLarge?.copyWith(
                        color: p.link,
                        fontSize: 34,
                      ),
                    ),
                    if (quando != null)
                      Text(
                        dataDoCarimbo(quando),
                        style: TipografiaRota.mono.copyWith(
                          color: p.link,
                          fontSize: 18,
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
  }
}

/// Fileira de bolinhas com o progresso do passaporte: azuis as recebidas,
/// amarela tracejada a próxima e tracejadas as que faltam.
class PontosDoPassaporte extends StatelessWidget {
  const PontosDoPassaporte({
    super.key,
    required this.carimbos,
    this.diametro = 26,
    this.espaco = 8,
  });

  final List<Carimbo> carimbos;
  final double diametro;
  final double espaco;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final recebidos = contarRecebidos(carimbos);

    Widget ponto(Carimbo c) {
      return SizedBox.square(
        dimension: diametro,
        child: switch (c.situacao) {
          SituacaoDoCarimbo.recebido => DecoratedBox(
            decoration: BoxDecoration(color: p.link, shape: BoxShape.circle),
          ),
          SituacaoDoCarimbo.proximo => CirculoTracejado(
            cor: CoresRota.tinta,
            preenchimento: p.destaque,
            espessura: 2.5,
            tracos: 8,
          ),
          SituacaoDoCarimbo.falta => CirculoTracejado(
            cor: p.texto,
            espessura: 2.5,
            tracos: 8,
          ),
        },
      );
    }

    return Semantics(
      label: '$recebidos de ${carimbos.length} carimbos',
      excludeSemantics: true,
      child: Wrap(
        spacing: espaco,
        runSpacing: espaco,
        children: [for (final c in carimbos) ponto(c)],
      ),
    );
  }
}
