import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Estilos de pílula do design.
enum EstiloDePilula {
  /// Contorno de 3 dp, ex.: "Anoitece 18:12", "Sem sinal · salvo".
  contorno,

  /// Laranja com texto preto, para alertas, ex.: "34 °C".
  alerta,

  /// Chama atenção para uma ação, ex.: "Lanterna" à noite (contorno e texto
  /// amarelos na Noite; amarela com texto preto no Sol).
  destaque,
}

/// Etiqueta arredondada com ícone e texto curto. Cor nunca sozinha: sempre
/// tem ícone e texto.
class Pilula extends StatelessWidget {
  const Pilula({
    super.key,
    required this.icone,
    required this.texto,
    this.estilo = EstiloDePilula.contorno,
    this.rotuloSemantico,
    this.aoTocar,
  });

  final IconData icone;
  final String texto;
  final EstiloDePilula estilo;

  /// Texto lido pelo leitor de tela, quando o visível é curto demais.
  final String? rotuloSemantico;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;

    final (fundo, borda, cor) = switch (estilo) {
      EstiloDePilula.contorno => (p.superficie, p.borda, p.texto),
      EstiloDePilula.alerta => (p.alerta, p.borda, CoresRota.tinta),
      EstiloDePilula.destaque =>
        noite
            ? (p.superficie, p.destaque, p.destaque)
            : (p.destaque, p.borda, p.textoSobreDestaque),
    };
    final forma = StadiumBorder(
      side: BorderSide(color: borda, width: MedidasRota.borda),
    );

    return Semantics(
      button: aoTocar != null,
      label: rotuloSemantico ?? texto,
      excludeSemantics: true,
      child: Material(
        color: fundo,
        shape: forma,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MedidasRota.espacoM - 2,
                vertical: MedidasRota.espacoP - 2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icone, color: cor, size: 22),
                  const SizedBox(width: MedidasRota.espacoP),
                  Flexible(
                    child: Text(
                      texto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: cor,
                        fontWeight: TipografiaRota.extraNegrito,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
