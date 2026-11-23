import 'package:material_ui/material_ui.dart';

import '../../componentes/tela_provisoria.dart';

/// Aba Perfil. Vem numa próxima entrega.
class TelaPerfil extends StatelessWidget {
  const TelaPerfil({super.key});

  @override
  Widget build(BuildContext context) {
    return const TelaProvisoria(
      titulo: 'Perfil',
      icone: Icons.person,
      descricao:
          'Seus dados, o contato de emergência e as configurações do app.',
    );
  }
}
