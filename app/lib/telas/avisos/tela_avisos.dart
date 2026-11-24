import 'package:material_ui/material_ui.dart';

import '../../componentes/botao_voltar.dart';
import '../../componentes/cartao_de_aviso.dart';
import '../../modelos/aviso.dart';
import '../../tema/tema.dart';
import 'avisos_de_exemplo.dart';

/// Avisos da rota: alertas automáticos e recados da associação.
///
/// Abre de dentro da aba Caminho, então a barra de abas continua embaixo.
/// Por enquanto mostra os avisos de exemplo do design.
class TelaAvisos extends StatelessWidget {
  TelaAvisos({super.key, Iterable<Aviso>? avisos, DateTime? agora})
    : avisos = ordenarAvisos(avisos ?? avisosDeExemplo),
      agora = agora ?? momentoDosExemplos;

  final List<Aviso> avisos;
  final DateTime agora;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.margemTela,
            MedidasRota.espacoG,
            MedidasRota.margemTela,
            MedidasRota.espacoG,
          ),
          children: [
            Row(
              children: [
                const BotaoVoltar(),
                const SizedBox(width: MedidasRota.espacoM - 4),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Avisos', style: tema.textTheme.displaySmall),
                  ),
                ),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoM),
            Text(
              'Chegam quando há sinal e ficam salvos no celular.',
              style: tema.textTheme.bodyLarge,
            ),
            const SizedBox(height: MedidasRota.espacoM + 4),
            if (avisos.isEmpty)
              Text(
                'Nenhum aviso por enquanto.',
                style: tema.textTheme.titleMedium,
              ),
            for (final aviso in avisos) ...[
              CartaoDeAviso(aviso: aviso, agora: agora),
              const SizedBox(height: MedidasRota.espacoP + 4),
            ],
          ],
        ),
      ),
    );
  }
}
