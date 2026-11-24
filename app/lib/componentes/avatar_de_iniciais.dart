import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Primeira letra do primeiro e do último nome: "Ana Paula Ribeiro" → "AR".
String iniciais(String nome) {
  final partes = nome.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (partes.isEmpty) return '';
  final primeira = partes.first.characters.first;
  if (partes.length == 1) return primeira.toUpperCase();
  return (primeira + partes.last.characters.first).toUpperCase();
}

/// Círculo amarelo com as iniciais do peregrino.
class AvatarDeIniciais extends StatelessWidget {
  const AvatarDeIniciais({super.key, required this.nome, this.tamanho = 64});

  final String nome;
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    return ExcludeSemantics(
      child: Container(
        width: tamanho,
        height: tamanho,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.destaque,
          shape: BoxShape.circle,
          border: Border.all(color: CoresRota.tinta, width: MedidasRota.borda),
        ),
        child: Text(
          iniciais(nome),
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: p.textoSobreDestaque),
        ),
      ),
    );
  }
}
