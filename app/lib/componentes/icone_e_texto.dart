import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Ícone solto à esquerda e texto ao lado, alinhados pelo topo.
/// (Para o ícone dentro de um círculo, use `LinhaComIcone`.)
/// Ex.: "📍 Sua posição vai para Marcos e para a associação."
class IconeETexto extends StatelessWidget {
  const IconeETexto({super.key, required this.icone, required this.texto});

  final Widget icone;
  final Widget texto;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 32, child: Center(child: icone)),
        const SizedBox(width: MedidasRota.espacoM - 4),
        Expanded(child: texto),
      ],
    );
  }
}

/// Bolinha com um número ou ícone dentro, ex.: os passos "1, 2, 3" dos
/// primeiros socorros e o ✓ do alerta enviado.
class Bolinha extends StatelessWidget {
  const Bolinha({
    super.key,
    required this.fundo,
    required this.cor,
    this.texto,
    this.icone,
    this.tamanho = 28,
  }) : assert(texto != null || icone != null);

  final Color fundo;
  final Color cor;
  final String? texto;
  final IconData? icone;
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final texto = this.texto;
    return Container(
      width: tamanho,
      height: tamanho,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fundo, shape: BoxShape.circle),
      child: texto != null
          ? Text(
              texto,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: cor,
                fontWeight: TipografiaRota.extraNegrito,
                height: 1,
              ),
            )
          : Icon(icone, color: cor, size: tamanho * 0.64),
    );
  }
}
