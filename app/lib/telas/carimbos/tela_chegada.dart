import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/barra_de_progresso.dart';
import '../../componentes/caixa_de_aviso.dart';
import '../../componentes/item_com_estado.dart';
import '../../componentes/passo_com_rodape.dart';
import '../../dados/passaporte_exemplo.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Prévia da chegada. O roteador do app com serviços reais usa o Passaporte.
class TelaChegada extends StatefulWidget {
  const TelaChegada({super.key});

  @override
  State<TelaChegada> createState() => _TelaChegadaState();
}

class _TelaChegadaState extends State<TelaChegada> {
  var _pedido = PedidoDeExemplo.chegada;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);
    final total = PassaporteExemplo.carimbos.length;
    final recebeu =
        _pedido == PedidoDeExemplo.recebido ||
        _pedido == PedidoDeExemplo.emRevisao;
    final enviados = recebeu ? total : PassaporteExemplo.enviadosNaChegada;
    final proximo = _pedido.proximo;
    final corTopo = p.textoSobreCartaoDestaque;

    return PassoComRodape(
      faixa: DecoratedBox(
        decoration: BoxDecoration(
          color: p.cartaoDestaque,
          border: Border(
            bottom: BorderSide(color: p.borda, width: MedidasRota.borda),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              MedidasRota.margemTela,
              MedidasRota.espacoGG,
              MedidasRota.margemTela,
              MedidasRota.espacoG,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SIMULAÇÃO · ETAPA ${PassaporteExemplo.dias}',
                  style: tema.textTheme.labelMedium?.copyWith(
                    color: corTopo,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: MedidasRota.espacoP),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    _pedido.titulo,
                    style: tema.textTheme.displayMedium?.copyWith(
                      color: corTopo,
                    ),
                  ),
                ),
                const SizedBox(height: MedidasRota.espacoM - 4),
                Text(
                  '${PassaporteExemplo.quilometros} km em '
                  '${PassaporteExemplo.dias} dias · '
                  '$total de $total carimbos',
                  style: tema.textTheme.titleMedium?.copyWith(color: corTopo),
                ),
              ],
            ),
          ),
        ),
      ),
      conteudo: [
        CaixaDeAviso(icone: Icons.info_outline, texto: _pedido.aviso),
        const SizedBox(height: MedidasRota.espacoG),
        Text('Pedido de certificado', style: tema.textTheme.headlineSmall),
        const SizedBox(height: MedidasRota.espacoM),
        PassoDaLiberacao(
          situacao: EstadoDoItem.pronto,
          texto: '$total carimbos guardados no celular',
        ),
        PassoDaLiberacao(
          situacao: recebeu ? EstadoDoItem.pronto : EstadoDoItem.pendente,
          texto: 'Carimbos enviados · $enviados de $total',
          progresso: enviados / total,
        ),
        PassoDaLiberacao(
          situacao: recebeu ? EstadoDoItem.pronto : EstadoDoItem.pendente,
          texto: 'Envio do pedido',
        ),
        PassoDaLiberacao(
          situacao: _pedido == PedidoDeExemplo.emRevisao
              ? EstadoDoItem.emAndamento
              : EstadoDoItem.pendente,
          texto: 'Conferência da associação',
        ),
      ],
      rodape: [
        FilledButton(
          onPressed: () {
            if (proximo == null) {
              context.go(Rotas.certificado);
            } else {
              setState(() => _pedido = proximo);
            }
          },
          child: Text(_pedido.acao, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// Mostra o andamento do pedido com ícone, texto e legenda falada.
class PassoDaLiberacao extends StatelessWidget {
  const PassoDaLiberacao({
    super.key,
    required this.situacao,
    required this.texto,
    this.progresso,
  });

  final EstadoDoItem situacao;
  final String texto;

  /// De 0 a 1. Mostra a barra embaixo do texto.
  final double? progresso;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final progresso = this.progresso;
    final estado = switch (situacao) {
      EstadoDoItem.pronto => 'feito',
      EstadoDoItem.emAndamento => 'em andamento',
      EstadoDoItem.pendente => 'ainda não',
    };

    return Semantics(
      label: '$texto, $estado',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: MedidasRota.espacoM),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CirculoDeEstado(situacao, iconeEmAndamento: Icons.schedule),
            const SizedBox(width: MedidasRota.espacoM - 2),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      texto,
                      style: tema.textTheme.titleMedium?.copyWith(
                        fontWeight: situacao == EstadoDoItem.emAndamento
                            ? TipografiaRota.extraNegrito
                            : TipografiaRota.negrito,
                      ),
                    ),
                    if (progresso != null) ...[
                      const SizedBox(height: MedidasRota.espacoP),
                      BarraDeProgresso(
                        valor: progresso,
                        altura: 14,
                        corTrilho: p.superficie,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
