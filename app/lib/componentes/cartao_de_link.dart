import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Cartão que leva para outra tela: ícone, título, uma linha de explicação
/// e a seta à direita. Ex.: "Certificado · Liberado ao chegar em Aparecida".
class CartaoDeLink extends StatelessWidget {
  const CartaoDeLink({
    super.key,
    required this.icone,
    required this.titulo,
    required this.descricao,
    required this.aoTocar,
  });

  final IconData icone;
  final String titulo;
  final String descricao;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);

    return Semantics(
      button: true,
      label: '$titulo. $descricao',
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
                horizontal: MedidasRota.espacoG - 4,
                vertical: MedidasRota.espacoM - 4,
              ),
              child: Row(
                children: [
                  Icon(icone, size: 28),
                  const SizedBox(width: MedidasRota.espacoM),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(titulo, style: tema.textTheme.titleLarge),
                        Text(
                          descricao,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: p.texto,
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
