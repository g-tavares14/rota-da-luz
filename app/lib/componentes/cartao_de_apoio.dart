import 'package:material_ui/material_ui.dart';

import '../modelos/previa_da_caminhada.dart';
import '../tema/tema.dart';
import 'distancia.dart';
import 'icone_de_ponto.dart';

/// Ícone quadrado de um ponto: preto com ícone branco no Sol, contorno e
/// ícone amarelos na Noite.
class SeloDoPonto extends StatelessWidget {
  const SeloDoPonto({super.key, required this.tipo, this.tamanho = 40});

  final TipoDePonto tipo;
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: tamanho,
      height: tamanho,
      decoration: BoxDecoration(
        color: noite ? Colors.transparent : CoresRota.tinta,
        borderRadius: BorderRadius.circular(10),
        border: noite
            ? Border.all(color: p.destaque, width: MedidasRota.borda)
            : null,
      ),
      child: Icon(
        iconeDoPonto(tipo),
        size: tamanho * 0.6,
        color: noite ? p.destaque : CoresRota.branco,
      ),
    );
  }
}

/// Cartão de ponto de apoio: "Água · Bica pública · 1,2 km".
class CartaoDeApoio extends StatelessWidget {
  const CartaoDeApoio({super.key, required this.ponto, this.aoTocar});

  final PontoDeApoio ponto;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final noite = tema.brightness == Brightness.dark;
    final distancia = formatarKm(ponto.distanciaKm);

    return Semantics(
      button: aoTocar != null,
      label: '${ponto.titulo}, ${ponto.descricao}, a $distancia',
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
                vertical: MedidasRota.espacoP + 2,
              ),
              child: Row(
                children: [
                  SeloDoPonto(tipo: ponto.tipo),
                  const SizedBox(width: MedidasRota.espacoG),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ponto.titulo,
                          style: tema.textTheme.titleLarge?.copyWith(
                            height: 1.15,
                          ),
                        ),
                        Text(
                          ponto.descricao,
                          style: tema.textTheme.titleSmall?.copyWith(
                            color: noite ? p.textoSecundario : p.texto,
                            fontWeight: TipografiaRota.semiNegrito,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: MedidasRota.espacoP),
                  Text(distancia, style: tema.textTheme.headlineSmall),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
