import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Cartão que abre outra tela: ícone, título, resumo e a seta ›.
/// Ex.: "Contato de emergência · Marcos · (12) 99876-5432".
class CartaoDeAtalho extends StatelessWidget {
  const CartaoDeAtalho({
    super.key,
    required this.icone,
    required this.titulo,
    required this.resumo,
    required this.aoTocar,
  });

  final IconData icone;
  final String titulo;
  final String resumo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);

    return Semantics(
      button: true,
      label: '$titulo. $resumo',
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
              minHeight: MedidasRota.alturaBotao,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MedidasRota.espacoM,
                vertical: 10,
              ),
              child: Row(
                children: [
                  Icon(icone, size: 28),
                  const SizedBox(width: MedidasRota.espacoM),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(titulo, style: tema.textTheme.titleMedium),
                        Text(
                          resumo,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: p.texto,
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
