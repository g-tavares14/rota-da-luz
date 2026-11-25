import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/caixa_de_aviso.dart';
import '../../componentes/selo_de_carimbo.dart';
import '../../dados/passaporte_exemplo.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// "Você ganhou o carimbo de ...": aparece quando o carimbo chega, pelo GPS
/// ao entrar na cidade ou pelo QR do painel.
///
/// Por enquanto usa o passaporte de exemplo. Com [peloQr], a cidade que
/// ainda não tinha carimbo é carimbada agora (simulação da leitura do QR).
class TelaCarimboRecebido extends StatelessWidget {
  const TelaCarimboRecebido({
    super.key,
    required this.idDaCidade,
    this.peloQr = false,
    this.agora,
  });

  final String idDaCidade;
  final bool peloQr;

  /// Hora atual. Só os testes precisam passar.
  final DateTime? agora;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final agora = this.agora ?? DateTime.now();

    var passaporte = PassaporteExemplo.carimbos;
    final original = PassaporteExemplo.porId(idDaCidade);
    if (original != null && !original.recebido && peloQr) {
      passaporte = PassaporteExemplo.carimbar(idDaCidade, quando: agora);
    }
    final carimbo = passaporte.where((c) => c.id == idDaCidade).firstOrNull;

    if (carimbo == null || !carimbo.recebido) {
      return _SemCarimbo(cidade: carimbo?.cidade);
    }

    final recebidos = contarRecebidos(passaporte);
    final confirmacao = carimbo.confirmacao == ConfirmacaoDoCarimbo.qr
        ? 'confirmado pelo QR'
        : 'confirmado pelo GPS';

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  MedidasRota.margemTela,
                  MedidasRota.espacoGG,
                  MedidasRota.margemTela,
                  MedidasRota.espacoG,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: SeloGrande(carimbo: carimbo)),
                    const SizedBox(height: MedidasRota.espacoGG),
                    Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        'Você ganhou o carimbo de ${carimbo.cidade}',
                        style: tema.textTheme.headlineLarge,
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoM),
                    Row(
                      children: [
                        Icon(
                          carimbo.confirmacao == ConfirmacaoDoCarimbo.qr
                              ? Icons.qr_code_2
                              : Icons.location_on_outlined,
                          size: 26,
                        ),
                        const SizedBox(width: MedidasRota.espacoP + 2),
                        Expanded(
                          child: Text(
                            '${quandoFoi(carimbo.quando!, agora: agora)} · '
                            '$confirmacao',
                            style: tema.textTheme.titleMedium?.copyWith(
                              fontWeight: TipografiaRota.negrito,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (carimbo.guardadoNoCelular) ...[
                      const SizedBox(height: MedidasRota.espacoM),
                      const CaixaDeAviso(
                        icone: Icons.schedule,
                        texto:
                            'Salvo no celular. Vai para a associação quando '
                            'houver sinal.',
                        textoEmNegrito: true,
                      ),
                    ],
                    const SizedBox(height: MedidasRota.espacoG),
                    Text(
                      '$recebidos de ${passaporte.length} cidades',
                      style: tema.textTheme.titleMedium,
                    ),
                    const SizedBox(height: MedidasRota.espacoM - 4),
                    PontosDoPassaporte(carimbos: passaporte),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.margemTela,
                MedidasRota.espacoP,
                MedidasRota.margemTela,
                MedidasRota.espacoM,
              ),
              child: FilledButton(
                onPressed: () => context.go(Rotas.caminho),
                child: const Text('Continuar caminhada'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Endereço de uma cidade que não existe ou que ainda não foi carimbada.
class _SemCarimbo extends StatelessWidget {
  const _SemCarimbo({this.cidade});

  final String? cidade;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cidade = this.cidade;
    return Scaffold(
      appBar: AppBar(),
      body: Padding(
        padding: const EdgeInsets.all(MedidasRota.margemTela),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              cidade == null
                  ? 'Carimbo não encontrado'
                  : '$cidade ainda não foi carimbada',
              style: tema.textTheme.headlineLarge,
            ),
            const SizedBox(height: MedidasRota.espacoG),
            FilledButton(
              onPressed: () => context.go(Rotas.carimbos),
              child: const Text('Ver meus carimbos'),
            ),
          ],
        ),
      ),
    );
  }
}
