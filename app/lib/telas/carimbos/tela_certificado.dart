import 'package:material_ui/material_ui.dart';

import '../../componentes/botao_voltar.dart';
import '../../componentes/qr_de_exemplo.dart';
import '../../componentes/selo_de_carimbo.dart';
import '../../componentes/sol_da_rota.dart';
import '../../dados/passaporte_exemplo.dart';
import '../../tema/tema.dart';

/// Certificado de peregrinação, dentro da aba Carimbos.
///
/// Só visual: mostra o certificado de exemplo do design. O PDF, o
/// compartilhar e o QR de verificação de verdade vêm numa próxima entrega.
class TelaCertificado extends StatelessWidget {
  const TelaCertificado({super.key});

  void _avisarQueFalta(BuildContext context, String oQue) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$oQue chega numa próxima versão do app.')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    const estreito = EdgeInsets.symmetric(horizontal: 12);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.margemTela - 4,
            MedidasRota.espacoG,
            MedidasRota.margemTela - 4,
            MedidasRota.espacoG,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const BotaoVoltar(),
                  const SizedBox(width: MedidasRota.espacoM - 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Certificado',
                            style: tema.textTheme.headlineLarge,
                          ),
                        ),
                        Row(
                          children: [
                            const Icon(Icons.check_circle, size: 22),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Liberado em '
                                '${dataCompleta(PassaporteExemplo.fim)}',
                                style: tema.textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MedidasRota.espacoG - 4),
              const CartaoDoCertificado(),
              const SizedBox(height: MedidasRota.espacoM),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _avisarQueFalta(context, 'O PDF'),
                      style: FilledButton.styleFrom(padding: estreito),
                      icon: const Icon(Icons.download, size: 26),
                      label: const FittedBox(child: Text('Baixar PDF')),
                    ),
                  ),
                  const SizedBox(width: MedidasRota.espacoM - 4),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _avisarQueFalta(context, 'Compartilhar'),
                      style: OutlinedButton.styleFrom(padding: estreito),
                      icon: const Icon(Icons.ios_share, size: 24),
                      label: const FittedBox(child: Text('Compartilhar')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MedidasRota.espacoM),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.verified_user_outlined, size: 26),
                  const SizedBox(width: MedidasRota.espacoM - 4),
                  Expanded(
                    child: Text(
                      'Qualquer pessoa pode conferir pelo código em '
                      '${PassaporteExemplo.siteDaAssociacao}.',
                      style: tema.textTheme.bodyLarge?.copyWith(
                        fontWeight: TipografiaRota.semiNegrito,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// O certificado em si: moldura preta por fora, azul por dentro.
class CartaoDoCertificado extends StatelessWidget {
  const CartaoDoCertificado({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final todos = [
      for (final c in PassaporteExemplo.carimbos)
        c.copyWith(situacao: SituacaoDoCarimbo.recebido),
    ];
    final texto = tema.textTheme.bodyLarge?.copyWith(
      color: p.texto,
      fontWeight: TipografiaRota.semiNegrito,
    );
    final detalhe = tema.textTheme.bodyMedium?.copyWith(
      color: p.texto,
      fontWeight: TipografiaRota.semiNegrito,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao + 4),
        border: Border.all(color: p.borda, width: MedidasRota.borda),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MedidasRota.raioCampo),
            border: Border.all(color: p.link, width: MedidasRota.borda),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            child: Column(
              children: [
                SolDaRota(cor: p.link, largura: 46),
                const SizedBox(height: 6),
                Text(
                  'ROTA DA LUZ',
                  style: tema.textTheme.labelMedium?.copyWith(
                    color: p.link,
                    fontSize: 16,
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Certificado de peregrinação',
                  textAlign: TextAlign.center,
                  style: tema.textTheme.headlineMedium,
                ),
                const SizedBox(height: MedidasRota.espacoM - 4),
                Text(
                  PassaporteExemplo.nomeDoPeregrino,
                  textAlign: TextAlign.center,
                  style: tema.textTheme.headlineLarge,
                ),
                const SizedBox(height: MedidasRota.espacoP),
                Text(
                  'percorreu a pé os ${PassaporteExemplo.quilometros} km '
                  'entre Mogi das Cruzes e Aparecida, '
                  '${periodo(PassaporteExemplo.inicio, PassaporteExemplo.fim)}.',
                  textAlign: TextAlign.center,
                  style: texto,
                ),
                const SizedBox(height: MedidasRota.espacoM - 4),
                PontosDoPassaporte(carimbos: todos, diametro: 18, espaco: 6),
                const SizedBox(height: MedidasRota.espacoM - 4),
                Divider(color: p.texto, thickness: 2, height: 2),
                const SizedBox(height: MedidasRota.espacoM - 4),
                Row(
                  children: [
                    QrDeExemplo(
                      cor: p.texto,
                      fundo: p.superficie,
                      tamanho: 66,
                      semente: 21,
                    ),
                    const SizedBox(width: MedidasRota.espacoM - 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Código de verificação', style: detalhe),
                          Text(
                            PassaporteExemplo.codigoDoCertificado,
                            style: TipografiaRota.mono.copyWith(
                              color: p.texto,
                              fontSize: 17,
                            ),
                          ),
                          Text(
                            'Emitido por ${PassaporteExemplo.associacao}',
                            style: detalhe,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
