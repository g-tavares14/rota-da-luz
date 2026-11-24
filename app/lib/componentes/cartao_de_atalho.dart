import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Cartão que leva a outra tela: ícone, título, uma linha de apoio e a
/// seta. Ex.: "Primeiros socorros · Funciona sem internet".
class CartaoDeAtalho extends StatelessWidget {
  const CartaoDeAtalho({
    super.key,
    required this.icone,
    required this.titulo,
    required this.subtitulo,
    required this.aoTocar,
  });

  final IconData icone;
  final String titulo;
  final String subtitulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: '$titulo. $subtitulo',
      excludeSemantics: true,
      child: Material(
        color: p.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          side: BorderSide(color: p.borda, width: MedidasRota.borda),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: MedidasRota.alvoMinimo,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.espacoG - 6,
                MedidasRota.espacoP + 2,
                MedidasRota.espacoM - 4,
                MedidasRota.espacoP + 2,
              ),
              child: Row(
                children: [
                  Icon(icone, size: 28),
                  const SizedBox(width: MedidasRota.espacoM + 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(titulo, style: textos.titleMedium),
                        Text(
                          subtitulo,
                          style: textos.titleSmall?.copyWith(
                            fontWeight: TipografiaRota.semiNegrito,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: MedidasRota.espacoP),
                  const Icon(Icons.chevron_right, size: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
