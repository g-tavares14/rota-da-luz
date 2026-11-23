import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/tela_provisoria.dart';
import '../../navegacao/rotas.dart';

/// Cadastro do peregrino. Vem nas próximas entregas.
class TelaCadastro extends StatelessWidget {
  const TelaCadastro({super.key});

  @override
  Widget build(BuildContext context) {
    return TelaProvisoria(
      titulo: 'Cadastro',
      descricao:
          'Aqui você vai informar seus dados, confirmar o telefone '
          'por código e liberar as permissões do app.',
      mostrarVoltar: true,
      acoes: [
        // Atalho provisório para revisar a navegação até o cadastro existir.
        OutlinedButton(
          onPressed: () => context.go(Rotas.caminho),
          child: const Text('Ir para o app'),
        ),
      ],
    );
  }
}
