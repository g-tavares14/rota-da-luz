import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Botão quadrado de voltar, com borda de 3 dp, como no design.
class BotaoVoltar extends StatelessWidget {
  const BotaoVoltar({super.key, this.aoTocar})
    : icone = Icons.chevron_left,
      rotulo = 'Voltar';

  /// Mesmo botão com um X, para fechar telas que abrem por cima
  /// (ex.: pedir ajuda).
  const BotaoVoltar.fechar({super.key, this.aoTocar})
    : icone = Icons.close,
      rotulo = 'Fechar';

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
