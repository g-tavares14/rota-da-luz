import 'package:material_ui/material_ui.dart';

import 'botao_voltar.dart';

/// Topo das telas de entrada: botão de voltar e, quando faz parte do
/// cadastro, o "PASSO 1 DE 3" à direita.
class CabecalhoDeEtapa extends StatelessWidget {
  const CabecalhoDeEtapa({super.key, this.passo, this.totalDePassos = 3});

  final int? passo;
  final int totalDePassos;

  @override
  Widget build(BuildContext context) {
    final passo = this.passo;
    return Row(
      children: [
        const BotaoVoltar(),
        const Spacer(),
        if (passo != null)
          Semantics(
            label: 'Passo $passo de $totalDePassos',
            excludeSemantics: true,
            child: Text(
              'PASSO $passo DE $totalDePassos',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(fontSize: 16),
            ),
          ),
      ],
    );
  }
}
