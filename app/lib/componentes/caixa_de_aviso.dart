import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Caixa com contorno, ícone à esquerda e um texto que começa em negrito.
/// Ex.: "Só este passo precisa de internet. Depois de entrar, ..."
class CaixaDeAviso extends StatelessWidget {
  const CaixaDeAviso({
    super.key,
    required this.icone,
    required this.destaque,
    required this.texto,
  });

  final IconData icone;
  final String destaque;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final estilo = Theme.of(context).textTheme.bodyLarge;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
        border: Border.all(color: p.borda, width: MedidasRota.borda),
      ),
      child: Padding(
        padding: const EdgeInsets.all(MedidasRota.espacoG - 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 28),
            const SizedBox(width: MedidasRota.espacoM),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: estilo,
                  children: [
                    TextSpan(
                      text: destaque,
                      style: const TextStyle(
                        fontWeight: TipografiaRota.extraNegrito,
                      ),
                    ),
                    TextSpan(text: ' $texto'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
