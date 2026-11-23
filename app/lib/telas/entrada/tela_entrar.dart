import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/tela_provisoria.dart';
import '../../navegacao/rotas.dart';

/// Entrada de quem já tem conta. Vem nas próximas entregas.
class TelaEntrar extends StatelessWidget {
  const TelaEntrar({super.key});

  @override
  Widget build(BuildContext context) {
    return TelaProvisoria(
      titulo: 'Entrar',
      descricao:
          'Aqui você vai entrar com o telefone cadastrado e receber '
          'um código de confirmação.',
      mostrarVoltar: true,
      acoes: [
        // Atalho provisório para revisar a navegação até o login existir.
        OutlinedButton(
          onPressed: () => context.go(Rotas.caminho),
          child: const Text('Ir para o app'),
        ),
      ],
    );
  }
}
