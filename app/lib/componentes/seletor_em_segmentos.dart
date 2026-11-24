import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Uma opção de [SeletorEmSegmentos].
class Segmento<T> {
  const Segmento({required this.valor, required this.rotulo, this.icone});

  final T valor;
  final String rotulo;
  final IconData? icone;
}

/// Botões lado a lado para escolher uma opção, ex.: "Sol · Noite · Auto".
///
/// A escolhida fica amarela e o ícone dela vira um ✓, para a escolha não
/// depender só da cor.
class SeletorEmSegmentos<T> extends StatelessWidget {
  const SeletorEmSegmentos({
    super.key,
    required this.segmentos,
    required this.selecionado,
    required this.aoEscolher,
  });

  final List<Segmento<T>> segmentos;
  final T selecionado;
  final ValueChanged<T> aoEscolher;

  @override
  Widget build(BuildContext context) {
    // IntrinsicHeight deixa os botões da mesma altura mesmo dentro de uma
    // lista que rola, quando um rótulo quebra em duas linhas.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, segmento) in segmentos.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: _BotaoDeSegmento(
                key: ValueKey('segmento-${segmento.rotulo}'),
                segmento: segmento,
                selecionado: segmento.valor == selecionado,
                aoTocar: () => aoEscolher(segmento.valor),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BotaoDeSegmento extends StatelessWidget {
  const _BotaoDeSegmento({
    super.key,
    required this.segmento,
    required this.selecionado,
    required this.aoTocar,
  });

  final Segmento<Object?> segmento;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final cor = selecionado ? p.textoSobreDestaque : p.texto;
    final contorno =
        selecionado && Theme.of(context).brightness == Brightness.dark
        ? p.destaque
        : p.borda;
    final icone = selecionado ? Icons.check : segmento.icone;

    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selecionado,
      label: segmento.rotulo,
      excludeSemantics: true,
      child: Material(
        color: selecionado ? p.destaque : p.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MedidasRota.raioBotao),
          side: BorderSide(color: contorno, width: MedidasRota.borda),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: MedidasRota.alvoMinimo,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icone != null) ...[
                    Icon(icone, color: cor, size: 24),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      segmento.rotulo,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(color: cor),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
