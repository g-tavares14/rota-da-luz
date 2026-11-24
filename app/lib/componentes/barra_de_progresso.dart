import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Barra de progresso grossa, com contorno, como a do download do pacote.
///
/// Padrão: preenchimento na cor do texto e trilho na cor do fundo, o que
/// funciona no Sol e na Noite.
class BarraDeProgresso extends StatelessWidget {
  const BarraDeProgresso({
    super.key,
    required this.valor,
    this.corPreenchimento,
    this.corTrilho,
    this.corBorda,
    this.altura = 20,
  });

  /// De 0 a 1.
  final double valor;
  final Color? corPreenchimento;
  final Color? corTrilho;
  final Color? corBorda;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final raio = BorderRadius.circular(altura / 2);
    final preenchimento = corPreenchimento ?? p.texto;

    return ExcludeSemantics(
      child: Container(
        height: altura,
        decoration: BoxDecoration(
          color: corTrilho ?? p.fundo,
          borderRadius: raio,
          border: Border.all(
            color: corBorda ?? preenchimento,
            width: MedidasRota.borda,
          ),
        ),
        child: ClipRRect(
          borderRadius: raio,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: valor.clamp(0.0, 1.0),
              heightFactor: 1,
              child: ColoredBox(color: preenchimento),
            ),
          ),
        ),
      ),
    );
  }
}
