import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';
import 'circulo_tracejado.dart';

/// Em que pé está uma parte de um processo, ex.: um item do pacote offline.
enum EstadoDoItem { pronto, emAndamento, pendente }

/// Linha com um círculo de estado à esquerda (✓ preto, ↓ amarelo ou
/// tracejado) e o texto. O estado também vai por escrito para o leitor de
/// tela, e "em andamento" mostra uma legenda: cor nunca sozinha.
class ItemComEstado extends StatelessWidget {
  const ItemComEstado({
    super.key,
    required this.texto,
    required this.estado,
    this.legendaEmAndamento = 'baixando agora',
  });

  final String texto;
  final EstadoDoItem estado;
  final String legendaEmAndamento;

  String get _estadoFalado => switch (estado) {
    EstadoDoItem.pronto => 'pronto',
    EstadoDoItem.emAndamento => legendaEmAndamento,
    EstadoDoItem.pendente => 'na fila',
  };

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);

    return Semantics(
      label: '$texto: $_estadoFalado',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            CirculoDeEstado(estado),
            const SizedBox(width: MedidasRota.espacoM - 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    texto,
                    style: tema.textTheme.titleMedium?.copyWith(fontSize: 19),
                  ),
                  if (estado == EstadoDoItem.emAndamento)
                    Text(
                      legendaEmAndamento,
                      style: tema.textTheme.bodyMedium?.copyWith(
                        color: p.texto,
                        fontSize: 15,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CirculoDeEstado extends StatelessWidget {
  const CirculoDeEstado(this.estado, {super.key, this.envio = false});

  /// O envio do passaporte usa seta para cima; o download, para baixo.
  final bool envio;

  final EstadoDoItem estado;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    return SizedBox.square(
      dimension: envio ? 40 : 34,
      child: switch (estado) {
        EstadoDoItem.pronto => DecoratedBox(
          decoration: BoxDecoration(color: p.texto, shape: BoxShape.circle),
          child: Icon(Icons.check, color: p.fundo, size: envio ? 24 : 22),
        ),
        EstadoDoItem.emAndamento => DecoratedBox(
          decoration: BoxDecoration(
            color: p.destaque,
            shape: BoxShape.circle,
            border: Border.all(color: p.texto, width: MedidasRota.borda),
          ),
          child: Icon(
            envio ? Icons.arrow_upward : Icons.arrow_downward,
            color: p.textoSobreDestaque,
            size: envio ? 20 : 18,
          ),
        ),
        EstadoDoItem.pendente => CirculoTracejado(
          cor: p.texto,
          espessura: MedidasRota.borda,
          tracos: 10,
        ),
      },
    );
  }
}
