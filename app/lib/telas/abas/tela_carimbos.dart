import 'package:material_ui/material_ui.dart';

import '../../componentes/tela_provisoria.dart';

/// Aba Carimbos. Vem numa próxima entrega.
class TelaCarimbos extends StatelessWidget {
  const TelaCarimbos({super.key});

  @override
  Widget build(BuildContext context) {
    return const TelaProvisoria(
      titulo: 'Carimbos',
      icone: Icons.approval,
      descricao: 'O seu passaporte. O carimbo de cada cidade aparece aqui sozinho quando você chega.',
    );
  }
}
