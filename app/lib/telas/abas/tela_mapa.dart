import 'package:material_ui/material_ui.dart';

import '../../componentes/tela_provisoria.dart';

/// Aba Mapa. Vem numa próxima entrega.
class TelaMapa extends StatelessWidget {
  const TelaMapa({super.key});

  @override
  Widget build(BuildContext context) {
    return const TelaProvisoria(
      titulo: 'Mapa',
      icone: Icons.map,
      descricao: 'O mapa da rota que funciona sem internet, com a sua posição e os pontos de apoio.',
    );
  }
}
