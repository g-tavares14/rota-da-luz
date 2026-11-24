import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Barra de progresso com contorno, como a do cartão "Próximo ponto".
///
/// No Sol o preenchimento é preto sobre branco; na Noite é amarelo sobre
/// preto. O texto "14,6 de 27 km feitos" vai sempre junto (cor nunca
/// sozinha), por isso a barra não é lida pelo leitor de tela.
class BarraDeProgresso extends StatelessWidget {
  const BarraDeProgresso({super.key, required this.valor, this.altura = 26});

  /// De 0 a 1.
  final double valor;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;
    final preenchimento = noite ? p.destaque : CoresRota.tinta;
    final trilho = noite ? CoresRota.preto : CoresRota.branco;
    final contorno = noite ? p.borda : CoresRota.tinta;

    return ExcludeSemantics(
      child: Container(
        height: altura,
        decoration: ShapeDecoration(
          color: trilho,
          shape: StadiumBorder(
            side: BorderSide(color: contorno, width: MedidasRota.borda),
          ),
        ),
        padding: const EdgeInsets.all(2),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: valor.clamp(0, 1),
            heightFactor: 1,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: preenchimento,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
