import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';
import 'barra_de_progresso.dart';
import 'distancia.dart';

/// Cartão principal da aba Caminho: o próximo ponto, quanto falta e quanto
/// já foi feito na etapa.
///
/// Amarelo no Sol. Na Noite fica escuro com borda amarela e a distância em
/// amarelo, para não ofuscar.
class CartaoProximoPonto extends StatelessWidget {
  const CartaoProximoPonto({
    super.key,
    required this.lugar,
    required this.faltaKm,
    required this.tempoEstimado,
    required this.chegada,
    required this.feitoKm,
    required this.totalKm,
    this.aoVerNoMapa,
  });

  final String lugar;
  final double faltaKm;

  /// Ex.: "≈ 3 h a pé".
  final String tempoEstimado;

  /// Ex.: "~15:40".
  final String chegada;
  final double feitoKm;
  final double totalKm;
  final VoidCallback? aoVerNoMapa;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final noite = tema.brightness == Brightness.dark;
    final texto = p.textoSobreCartaoDestaque;
    final secundario = noite ? p.textoSecundario : texto;
    final corDistancia = noite ? p.destaque : texto;
    final corLink = noite ? p.link : texto;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.cartaoDestaque,
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao + 4),
        border: Border.all(
          color: noite ? p.destaque : CoresRota.tinta,
          width: MedidasRota.borda,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          MedidasRota.espacoG - 6,
          MedidasRota.espacoM,
          MedidasRota.espacoG - 6,
          MedidasRota.espacoM,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'PRÓXIMO PONTO',
              style: tema.textTheme.labelMedium?.copyWith(color: secundario),
            ),
            const SizedBox(height: 2),
            Text(
              lugar,
              style: tema.textTheme.headlineMedium?.copyWith(color: texto),
            ),
            const SizedBox(height: MedidasRota.espacoP),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Encolhe em telas estreitas ou com letra grande do sistema.
                Flexible(
                  flex: 3,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      label: 'Faltam ${formatarKm(faltaKm)}',
                      excludeSemantics: true,
                      child: Text(
                        formatarKm(faltaKm),
                        style: tema.textTheme.displayLarge?.copyWith(
                          color: corDistancia,
                          fontSize: 52,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: MedidasRota.espacoM),
                Flexible(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        tempoEstimado,
                        textAlign: TextAlign.end,
                        style: tema.textTheme.titleLarge?.copyWith(
                          color: texto,
                        ),
                      ),
                      Text(
                        'chegada $chegada',
                        textAlign: TextAlign.end,
                        style: tema.textTheme.titleSmall?.copyWith(
                          color: secundario,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoP + 4),
            BarraDeProgresso(
              valor: totalKm == 0 ? 0 : feitoKm / totalKm,
              altura: 18,
              // Na Noite: amarelo sobre preto, com a borda cinza.
              corPreenchimento: noite ? p.destaque : null,
              corBorda: noite ? p.borda : null,
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatarKm(feitoKm, comUnidade: false)} de '
                    '${formatarKm(totalKm)} feitos',
                    style: tema.textTheme.titleSmall?.copyWith(
                      color: texto,
                      fontSize: 17,
                    ),
                  ),
                ),
                if (aoVerNoMapa != null)
                  Semantics(
                    button: true,
                    label: 'Ver no mapa',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: aoVerNoMapa,
                      borderRadius: BorderRadius.circular(8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Align(
                          widthFactor: 1,
                          child: Text(
                            'Ver no mapa ›',
                            style: tema.textTheme.titleSmall?.copyWith(
                              color: corLink,
                              fontSize: 17,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
