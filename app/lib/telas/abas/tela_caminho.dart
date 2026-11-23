import 'package:material_ui/material_ui.dart';

import '../../componentes/tela_provisoria.dart';

/// Aba Caminho. Vem numa próxima entrega.
class TelaCaminho extends StatelessWidget {
  const TelaCaminho({super.key});

  @override
  Widget build(BuildContext context) {
    return const TelaProvisoria(
      titulo: 'Caminho',
      icone: Icons.signpost,
      descricao: 'A etapa do dia, o próximo ponto e o que tem pelo caminho: água, comida e pouso.',
    );
  }
}
