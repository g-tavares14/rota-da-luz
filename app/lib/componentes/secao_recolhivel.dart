import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Cartão que abre e fecha ao tocar no título. Aberto, o cabeçalho fica
/// laranja (cor de alerta, com texto preto) e mostra o ícone do assunto.
/// Ex.: os assuntos dos primeiros socorros.
class SecaoRecolhivel extends StatelessWidget {
  const SecaoRecolhivel({
    super.key,
    required this.titulo,
    required this.icone,
    required this.aberta,
    required this.aoTocar,
    required this.conteudo,
  });

  final String titulo;
  final IconData icone;
  final bool aberta;
  final VoidCallback aoTocar;
  final Widget conteudo;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;
    final raio = BorderRadius.circular(MedidasRota.raioCartao);
    final corTitulo = aberta ? p.textoSobreAlerta : p.texto;

    return Material(
      color: p.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: raio,
        side: BorderSide(
          color: aberta && Theme.of(context).brightness == Brightness.dark
              ? p.alerta
              : p.borda,
          width: MedidasRota.borda,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: aberta,
            label: titulo,
            excludeSemantics: true,
            child: Material(
              color: aberta ? p.fundoAlerta : p.superficie,
              child: InkWell(
                onTap: aoTocar,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 64),
                  padding: const EdgeInsets.symmetric(
                    horizontal: MedidasRota.espacoM,
                    vertical: MedidasRota.espacoP,
                  ),
                  decoration: aberta
                      ? BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: p.borda,
                              width: MedidasRota.borda,
                            ),
                          ),
                        )
                      : null,
                  child: Row(
                    children: [
                      if (aberta) ...[
                        Icon(icone, color: corTitulo, size: 28),
                        const SizedBox(width: MedidasRota.espacoP),
                      ],
                      Expanded(
                        child: Text(
                          titulo,
                          style: textos.titleLarge?.copyWith(
                            color: corTitulo,
                            fontSize: 19,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        aberta ? Icons.expand_less : Icons.expand_more,
                        color: corTitulo,
                        size: 30,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: aberta
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(
                      MedidasRota.espacoG - 6,
                      MedidasRota.espacoG - 6,
                      MedidasRota.espacoG - 6,
                      MedidasRota.espacoG - 6,
                    ),
                    child: conteudo,
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
