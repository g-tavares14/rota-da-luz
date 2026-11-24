import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/texto_de_trecho.dart';
import '../../dados/caminhada_exemplo.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Lista das 7 etapas, com o progresso da rota inteira.
class TelaEtapas extends StatelessWidget {
  const TelaEtapas({super.key, this.etapas = etapasDeExemplo});

  final List<Etapa> etapas;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final totalKm = etapas.fold<int>(0, (soma, e) => soma + e.km);
    final feitosKm = etapas
        .where((e) => e.situacao == SituacaoDaEtapa.feita)
        .fold<int>(0, (soma, e) => soma + e.km);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.espacoG - 4,
            MedidasRota.espacoG + 4,
            MedidasRota.espacoG - 4,
            MedidasRota.espacoG,
          ),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Etapas', style: tema.textTheme.displaySmall),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '$totalKm km · ${etapas.length} dias',
                    style: tema.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoM),
            _BarraDasEtapas(etapas: etapas),
            const SizedBox(height: MedidasRota.espacoP + 4),
            Text(
              '$feitosKm km feitos · faltam ${totalKm - feitosKm} km',
              style: tema.textTheme.titleSmall?.copyWith(fontSize: 17),
            ),
            const SizedBox(height: MedidasRota.espacoG - 4),
            for (final etapa in etapas) ...[
              CartaoDaEtapa(
                key: ValueKey('etapa-${etapa.numero}'),
                etapa: etapa,
                aoTocar: () => context.go(Rotas.etapa(etapa.numero)),
              ),
              const SizedBox(height: MedidasRota.espacoM),
            ],
          ],
        ),
      ),
    );
  }
}

/// Barra dividida em uma parte por etapa, do tamanho da distância de cada
/// uma: preta = feita, amarela = hoje, vazia = falta. O texto embaixo diz o
/// mesmo em palavras.
class _BarraDasEtapas extends StatelessWidget {
  const _BarraDasEtapas({required this.etapas});

  final List<Etapa> etapas;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: SizedBox(
        height: 18,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, etapa) in etapas.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                flex: etapa.km,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: switch (etapa.situacao) {
                      SituacaoDaEtapa.feita =>
                        noite ? CoresRota.branco : CoresRota.tinta,
                      SituacaoDaEtapa.hoje => p.destaque,
                      SituacaoDaEtapa.futura => p.superficie,
                    },
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: noite && etapa.situacao == SituacaoDaEtapa.futura
                          ? p.borda
                          : noite
                          ? CoresRota.branco
                          : CoresRota.tinta,
                      width: MedidasRota.borda,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Cartão de uma etapa na lista. A de hoje fica amarela, com seta.
class CartaoDaEtapa extends StatelessWidget {
  const CartaoDaEtapa({super.key, required this.etapa, this.aoTocar});

  final Etapa etapa;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final noite = tema.brightness == Brightness.dark;
    final hoje = etapa.situacao == SituacaoDaEtapa.hoje;
    final cor = hoje ? p.textoSobreDestaque : p.texto;
    final detalhe = [
      '${etapa.km} km',
      if (etapa.detalhe != null) etapa.detalhe!,
    ].join(' · ');
    final situacao = switch (etapa.situacao) {
      SituacaoDaEtapa.feita => 'feita',
      SituacaoDaEtapa.hoje => 'etapa de hoje',
      SituacaoDaEtapa.futura => 'ainda não feita',
    };

    return Semantics(
      button: aoTocar != null,
      label:
          'Etapa ${etapa.numero}, $situacao: '
          '${etapa.origem} até ${etapa.destino}, $detalhe',
      excludeSemantics: true,
      child: Material(
        color: hoje ? p.destaque : p.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          side: BorderSide(
            color: hoje && !noite ? CoresRota.tinta : p.borda,
            width: MedidasRota.borda,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MedidasRota.espacoM - 4,
              vertical: MedidasRota.espacoP + 2,
            ),
            child: Row(
              children: [
                _MarcaDaEtapa(etapa: etapa),
                const SizedBox(width: MedidasRota.espacoM - 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextoDeTrecho(
                        origem: etapa.origem,
                        destino: etapa.destino,
                        estilo: tema.textTheme.titleMedium?.copyWith(
                          color: cor,
                        ),
                      ),
                      Text(
                        detalhe,
                        style: tema.textTheme.titleSmall?.copyWith(color: cor),
                      ),
                    ],
                  ),
                ),
                if (hoje) Icon(Icons.chevron_right, size: 32, color: cor),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Círculo à esquerda: ✓ na feita, número nas outras.
class _MarcaDaEtapa extends StatelessWidget {
  const _MarcaDaEtapa({required this.etapa});

  final Etapa etapa;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;
    final cheio = noite ? CoresRota.branco : CoresRota.tinta;
    final sobreCheio = noite ? CoresRota.tinta : CoresRota.branco;
    final estilo = Theme.of(context).textTheme.titleLarge;

    return switch (etapa.situacao) {
      SituacaoDaEtapa.feita => Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: cheio, shape: BoxShape.circle),
        child: Icon(Icons.check, color: sobreCheio, size: 24),
      ),
      SituacaoDaEtapa.hoje => Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: CoresRota.tinta,
          shape: BoxShape.circle,
        ),
        child: Text(
          '${etapa.numero}',
          style: estilo?.copyWith(color: CoresRota.amareloLuz),
        ),
      ),
      SituacaoDaEtapa.futura => Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.texto, width: MedidasRota.borda),
        ),
        child: Text('${etapa.numero}', style: estilo),
      ),
    };
  }
}
