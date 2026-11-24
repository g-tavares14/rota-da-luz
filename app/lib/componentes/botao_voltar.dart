import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Botão quadrado de voltar, com borda de 3 dp, como no design.
///
/// Com `icone: Icons.close` e `rotulo: 'Fechar'` vira o botão de fechar das
/// telas em tela cheia (ex.: ler QR).
class BotaoVoltar extends StatelessWidget {
  const BotaoVoltar({
    super.key,
    this.aoTocar,
    this.icone = Icons.chevron_left,
    this.rotulo = 'Voltar',
  });

  /// Padrão: volta para a tela anterior.
  final VoidCallback? aoTocar;
  final IconData icone;
  final String rotulo;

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
          borderRadius: BorderRadius.circular(MedidasRota.raioCampo),
          side: BorderSide(color: p.borda, width: MedidasRota.borda),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar ?? () => context.pop(),
          child: SizedBox.square(
            dimension: MedidasRota.alvoMinimo,
            child: Icon(icone, size: 32),
          ),
        ),
      ),
    );
  }
}
