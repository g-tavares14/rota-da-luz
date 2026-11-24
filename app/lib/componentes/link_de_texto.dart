import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Link azul sublinhado, alinhado à esquerda, ex.: "Trocar número".
class LinkDeTexto extends StatelessWidget {
  const LinkDeTexto({
    super.key,
    required this.texto,
    required this.aoTocar,
    this.icone,
  });

  final String texto;
  final VoidCallback aoTocar;

  /// Ícone opcional antes do texto.
  final IconData? icone;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final estilo = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: p.link,
      decoration: TextDecoration.underline,
      decorationColor: p.link,
      decorationThickness: 2,
    );
    final icone = this.icone;

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        onPressed: aoTocar,
        style: TextButton.styleFrom(
          foregroundColor: p.link,
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, MedidasRota.alvoMinimo),
          textStyle: estilo,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icone != null) ...[
              Icon(icone, size: 28, color: p.link),
              const SizedBox(width: MedidasRota.espacoP + 4),
            ],
            Text(texto, style: estilo),
          ],
        ),
      ),
    );
  }
}
