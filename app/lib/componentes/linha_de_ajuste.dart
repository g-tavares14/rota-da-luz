import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Linha de configuração: título, explicação curta e o controle à direita.
/// Ex.: "Economia de bateria · GPS a cada 2 min ..." com o interruptor.
class LinhaDeAjuste extends StatelessWidget {
  const LinhaDeAjuste({
    super.key,
    required this.titulo,
    required this.descricao,
    required this.controle,
  });

  final String titulo;
  final String descricao;
  final Widget controle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: tema.textTheme.titleMedium),
              Text(
                descricao,
                style: tema.textTheme.bodyMedium?.copyWith(color: p.texto),
              ),
            ],
          ),
        ),
        const SizedBox(width: MedidasRota.espacoM),
        controle,
      ],
    );
  }
}
