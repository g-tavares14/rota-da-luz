import 'package:material_ui/material_ui.dart';

import '../../tema/tema.dart';

/// Painel branco que fica embaixo do mapa: um rótulo ("FALTAM"), a
/// distância grande e, à direita, o tempo a pé.
class PainelDoMapa extends StatelessWidget {
  const PainelDoMapa({
    super.key,
    required this.rotulo,
    required this.distancia,
    required this.tempo,
    required this.complemento,
    this.rodape,
  });

  final String rotulo;

  /// Ex.: "12,4 km".
  final String distancia;

  /// Ex.: "≈ 3 h a pé".
  final String tempo;

  /// Ex.: "até Redenção da Serra".
  final String complemento;
  final Widget? rodape;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final rodape = this.rodape;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(
          top: BorderSide(color: p.borda, width: MedidasRota.borda),
          left: BorderSide(color: p.borda, width: MedidasRota.borda),
          right: BorderSide(color: p.borda, width: MedidasRota.borda),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        MedidasRota.espacoG - 4,
        MedidasRota.espacoM,
        MedidasRota.espacoG - 4,
        MedidasRota.espacoM,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: '$rotulo $distancia, $tempo, $complemento',
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rotulo,
                        style: tema.textTheme.labelMedium?.copyWith(
                          fontSize: 16,
                          color: p.texto,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          distancia,
                          style: tema.textTheme.displayLarge,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: MedidasRota.espacoM),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          tempo,
                          textAlign: TextAlign.end,
                          style: tema.textTheme.titleLarge,
                        ),
                        Text(
                          complemento,
                          textAlign: TextAlign.end,
                          style: tema.textTheme.titleSmall?.copyWith(
                            fontWeight: TipografiaRota.semiNegrito,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (rodape != null) ...[
            const SizedBox(height: MedidasRota.espacoM - 4),
            rodape,
          ],
        ],
      ),
    );
  }
}

/// Botão quadrado sobre o mapa (camadas, centralizar em mim).
class BotaoDoMapa extends StatelessWidget {
  const BotaoDoMapa({
    super.key,
    required this.icone,
    required this.rotulo,
    required this.aoTocar,
  });

  final IconData icone;
  final String rotulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    return Semantics(
      button: true,
      label: rotulo,
      excludeSemantics: true,
      child: Material(
        color: p.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MedidasRota.raioBotao),
          side: BorderSide(color: p.borda, width: MedidasRota.borda),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: SizedBox.square(
            dimension: MedidasRota.alvoMinimo,
            child: Icon(icone, size: 30),
          ),
        ),
      ),
    );
  }
}

/// Filtro liga/desliga dos pontos no mapa ("Água", "Comida", "Pouso").
/// Ligado fica cheio (e o leitor de tela diz "selecionado").
class FiltroDoMapa extends StatelessWidget {
  const FiltroDoMapa({
    super.key,
    required this.icone,
    required this.rotulo,
    required this.ligado,
    required this.aoTocar,
  });

  final IconData icone;
  final String rotulo;
  final bool ligado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;
    final fundoLigado = noite ? p.destaque : CoresRota.tinta;
    final textoLigado = noite ? CoresRota.tinta : CoresRota.branco;
    final cor = ligado ? textoLigado : p.texto;

    return Semantics(
      button: true,
      toggled: ligado,
      label: 'Mostrar $rotulo no mapa',
      excludeSemantics: true,
      child: Material(
        color: ligado ? fundoLigado : p.superficie,
        shape: StadiumBorder(
          side: BorderSide(
            color: ligado ? fundoLigado : p.borda,
            width: MedidasRota.borda,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: MedidasRota.alvoMinimo - 4,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MedidasRota.espacoM - 4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icone, size: 22, color: cor),
                  const SizedBox(width: 6),
                  Text(
                    rotulo,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: cor),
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
