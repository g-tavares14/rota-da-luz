import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Caixa de marcar grande com o texto ao lado. A linha inteira é o alvo
/// de toque (56 dp de altura).
class CaixaDeMarcar extends StatelessWidget {
  const CaixaDeMarcar({
    super.key,
    required this.rotulo,
    required this.marcada,
    required this.aoMudar,
  });

  final String rotulo;
  final bool marcada;
  final ValueChanged<bool> aoMudar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);

    return Semantics(
      checked: marcada,
      label: rotulo,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => aoMudar(!marcada),
        borderRadius: BorderRadius.circular(MedidasRota.raioCampo),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: MedidasRota.alvoMinimo),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: marcada ? p.texto : p.superficie,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: p.texto, width: MedidasRota.borda),
                ),
                child: marcada
                    ? Icon(Icons.check, color: p.fundo, size: 24)
                    : null,
              ),
              const SizedBox(width: MedidasRota.espacoM - 4),
              Expanded(
                child: Text(
                  rotulo,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontSize: 19,
                    fontWeight: TipografiaRota.negrito,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
