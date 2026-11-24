import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Caixa com contorno, ícone à esquerda e um texto que pode começar em
/// negrito. Ex.: "Só este passo precisa de internet. Depois de entrar, ..."
class CaixaDeAviso extends StatelessWidget {
  const CaixaDeAviso({
    super.key,
    required this.icone,
    this.destaque,
    required this.texto,
    this.textoEmNegrito = false,
  });

  final IconData icone;

  /// Começo do texto em negrito. Opcional.
  final String? destaque;
  final String texto;

  /// Deixa o texto todo em negrito, ex.: "Salvo no celular. Vai para a
  /// associação quando houver sinal."
  final bool textoEmNegrito;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final estilo = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontWeight: textoEmNegrito ? TipografiaRota.negrito : null);
    final destaque = this.destaque;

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
                    if (destaque != null)
                      TextSpan(
                        text: '$destaque ',
                        style: const TextStyle(
                          fontWeight: TipografiaRota.extraNegrito,
                        ),
                      ),
                    TextSpan(text: texto),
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
