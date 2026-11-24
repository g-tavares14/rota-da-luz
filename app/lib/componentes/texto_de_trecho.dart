import 'package:material_ui/material_ui.dart';

/// "Paraibuna → Redenção da Serra", com a seta desenhada como ícone (a
/// fonte Atkinson não tem o caractere →). O leitor de tela lê "até".
class TextoDeTrecho extends StatelessWidget {
  const TextoDeTrecho({
    super.key,
    required this.origem,
    required this.destino,
    this.estilo,
  });

  final String origem;
  final String destino;
  final TextStyle? estilo;

  @override
  Widget build(BuildContext context) {
    final estilo = DefaultTextStyle.of(context).style.merge(this.estilo);
    final tamanho = estilo.fontSize ?? 18;
    return Semantics(
      label: '$origem até $destino',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          style: estilo,
          children: [
            TextSpan(text: '$origem '),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(
                Icons.arrow_forward,
                size: tamanho * 1.05,
                color: estilo.color,
                weight: 700,
              ),
            ),
            TextSpan(text: ' $destino'),
          ],
        ),
      ),
    );
  }
}
