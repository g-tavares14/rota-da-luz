import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Ícone num círculo com contorno e um texto ao lado, para listas curtas
/// do tipo "o que acontece agora". O texto aceita trechos em negrito.
class LinhaComIcone extends StatelessWidget {
  const LinhaComIcone({
    super.key,
    required this.icone,
    required this.texto,
    this.cor,
    this.quartosDeVolta = 0,
  });

  final IconData icone;
  final InlineSpan texto;

  /// Cor do círculo e do ícone. Padrão: cor do texto. Ex.: azul para
  /// carimbo, que é a cor dos carimbos no app.
  final Color? cor;

  /// Gira o ícone em quartos de volta, ex.: 1 deixa a bateria deitada.
  final int quartosDeVolta;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final cor = this.cor ?? p.texto;

    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: cor, width: MedidasRota.borda),
          ),
          child: RotatedBox(
            quarterTurns: quartosDeVolta,
            child: Icon(icone, color: cor, size: 24),
          ),
        ),
        const SizedBox(width: MedidasRota.espacoM - 4),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: Theme.of(context).textTheme.bodyLarge,
              children: [texto],
            ),
          ),
        ),
      ],
    );
  }
}
