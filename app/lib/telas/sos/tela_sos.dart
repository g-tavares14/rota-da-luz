import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/tela_provisoria.dart';

/// Pedido de socorro. Vem numa próxima entrega.
class TelaSos extends StatelessWidget {
  const TelaSos({super.key});

  @override
  Widget build(BuildContext context) {
    return TelaProvisoria(
      titulo: 'SOS',
      icone: Icons.sos,
      descricao:
          'Aqui você vai segurar o botão por 3 segundos para enviar '
          'sua localização ao contato de emergência e à associação, até por '
          'SMS. Em emergência ligue 193 (Bombeiros), 192 (SAMU) ou '
          '190 (Polícia).',
      acoes: [
        OutlinedButton(
          onPressed: () => context.pop(),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}
