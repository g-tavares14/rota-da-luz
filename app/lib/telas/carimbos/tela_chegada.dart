import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/caixa_de_aviso.dart';
import '../../componentes/circulo_tracejado.dart';
import '../../dados/passaporte_exemplo.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Situação de cada passo da liberação do certificado.
enum SituacaoDoPasso { feito, andando, falta }

/// "Você chegou a Aparecida!": fim da peregrinação e os passos até o
/// certificado ser liberado.
///
/// Só visual: os passos e o envio (6 de 9) são de exemplo. O envio e a
/// conferência de verdade vêm com a API.
class TelaChegada extends StatelessWidget {
  const TelaChegada({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);
    final total = PassaporteExemplo.carimbos.length;
    const enviados = 6;
    final corTopo = p.textoSobreCartaoDestaque;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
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
                      'ETAPA ${PassaporteExemplo.dias} CONCLUÍDA',
                      style: tema.textTheme.labelMedium?.copyWith(
                        color: corTopo,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoP),
                    Semantics(
                      header: true,
                      child: Text(
                        'Você chegou a Aparecida!',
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
                      style: tema.textTheme.titleMedium?.copyWith(
                        color: corTopo,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.margemTela,
                MedidasRota.espacoG,
                MedidasRota.margemTela,
                MedidasRota.espacoG,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Liberando o seu certificado',
                    style: tema.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: MedidasRota.espacoM),
                  PassoDaLiberacao(
                    situacao: SituacaoDoPasso.feito,
                    texto: '$total carimbos guardados no celular',
                  ),
                  PassoDaLiberacao(
                    situacao: SituacaoDoPasso.andando,
                    texto: 'Enviando para a associação · $enviados de $total',
                    progresso: enviados / total,
                  ),
                  const PassoDaLiberacao(
                    situacao: SituacaoDoPasso.falta,
                    texto: 'Conferência da associação',
                  ),
                  const PassoDaLiberacao(
                    situacao: SituacaoDoPasso.falta,
                    texto: 'Certificado liberado',
                  ),
                  const SizedBox(height: MedidasRota.espacoP),
                  const CaixaDeAviso(
                    icone: Icons.verified_user_outlined,
                    texto:
                        'Leva alguns minutos. Se algo precisar de revisão, uma '
                        'pessoa da associação confere e avisamos aqui. Nada é '
                        'recusado automaticamente.',
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.margemTela,
                MedidasRota.espacoP,
                MedidasRota.margemTela,
                MedidasRota.espacoM,
              ),
              child: FilledButton(
                onPressed: () => context.go(Rotas.certificado),
                child: const Text('Ver meu certificado'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Uma linha da lista "Liberando o seu certificado": bolinha com a
/// situação (✓ feito, ↑ enviando, tracejada falta) e o texto.
class PassoDaLiberacao extends StatelessWidget {
  const PassoDaLiberacao({
    super.key,
    required this.situacao,
    required this.texto,
    this.progresso,
  });

  final SituacaoDoPasso situacao;
  final String texto;

  /// De 0 a 1. Mostra a barra embaixo do texto.
  final double? progresso;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    const lado = 40.0;
    final progresso = this.progresso;

    final Widget bolinha = switch (situacao) {
      SituacaoDoPasso.feito => Container(
        width: lado,
        height: lado,
        decoration: BoxDecoration(color: p.texto, shape: BoxShape.circle),
        child: Icon(Icons.check, color: p.fundo, size: 24),
      ),
      SituacaoDoPasso.andando => Container(
        width: lado,
        height: lado,
        decoration: BoxDecoration(
          color: p.destaque,
          shape: BoxShape.circle,
          border: Border.all(color: p.texto, width: MedidasRota.borda),
        ),
        child: Icon(Icons.arrow_upward, color: p.textoSobreDestaque, size: 20),
      ),
      SituacaoDoPasso.falta => SizedBox.square(
        dimension: lado,
        child: CirculoTracejado(cor: p.texto, tracos: 10),
      ),
    };

    final estado = switch (situacao) {
      SituacaoDoPasso.feito => 'feito',
      SituacaoDoPasso.andando => 'em andamento',
      SituacaoDoPasso.falta => 'ainda não',
    };

    return Semantics(
      label: '$texto, $estado',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: MedidasRota.espacoM),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bolinha,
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
                        fontWeight: situacao == SituacaoDoPasso.andando
                            ? TipografiaRota.extraNegrito
                            : TipografiaRota.negrito,
                      ),
                    ),
                    if (progresso != null) ...[
                      const SizedBox(height: MedidasRota.espacoP),
                      _Barra(valor: progresso),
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

class _Barra extends StatelessWidget {
  const _Barra({required this.valor});

  final double valor;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    return Container(
      height: 14,
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: p.texto, width: MedidasRota.borda),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: valor.clamp(0.0, 1.0),
        heightFactor: 1,
        child: ColoredBox(color: p.texto),
      ),
    );
  }
}
