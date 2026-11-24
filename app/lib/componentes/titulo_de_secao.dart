import 'package:material_ui/material_ui.dart';

/// Sobretítulo de seção em caixa alta, ex.: "SEGURANÇA", "CELULAR".
class TituloDeSecao extends StatelessWidget {
  const TituloDeSecao(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        texto.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(fontSize: 16),
      ),
    );
  }
}
