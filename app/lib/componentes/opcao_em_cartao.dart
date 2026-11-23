import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Uma opção de escolha única em formato de botão grande, ex.: "A pé" e
/// "De bike". A escolhida fica amarela e ganha um ✓ (cor nunca sozinha).
class OpcaoEmCartao extends StatelessWidget {
  const OpcaoEmCartao({
    super.key,
    required this.rotulo,
    required this.icone,
    required this.selecionada,
    required this.aoTocar,
  });

  final String rotulo;
  final IconData icone;
  final bool selecionada;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final cor = selecionada ? p.textoSobreDestaque : p.texto;
    final contorno =
        selecionada && Theme.of(context).brightness == Brightness.dark
        ? p.destaque
        : p.borda;

    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selecionada,
      label: rotulo,
      excludeSemantics: true,
      child: Material(
        color: selecionada ? p.destaque : p.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MedidasRota.raioBotao),
          side: BorderSide(color: contorno, width: MedidasRota.borda),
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
                vertical: MedidasRota.espacoP,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icone, color: cor, size: 26),
                  const SizedBox(width: MedidasRota.espacoP),
                  Flexible(
                    child: Text(
                      rotulo,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(color: cor),
                    ),
                  ),
                  if (selecionada) ...[
                    const SizedBox(width: MedidasRota.espacoP),
                    Icon(Icons.check, color: cor, size: 26),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
