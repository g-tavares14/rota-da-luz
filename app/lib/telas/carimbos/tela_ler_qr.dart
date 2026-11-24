import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/botao_voltar.dart';
import '../../componentes/qr_de_exemplo.dart';
import '../../dados/passaporte_exemplo.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Plano B do carimbo: ler o QR do painel da Rota da Luz na cidade.
///
/// Só visual: a câmera, a lanterna e o NFC de verdade vêm numa próxima
/// entrega. O quadro mostra um QR de exemplo no lugar da câmera, e
/// "Digitar código" simula a leitura carimbando a próxima cidade.
class TelaLerQr extends StatefulWidget {
  const TelaLerQr({super.key});

  @override
  State<TelaLerQr> createState() => _TelaLerQrState();
}

class _TelaLerQrState extends State<TelaLerQr> {
  bool _lanterna = false;

  Future<void> _digitarCodigo() async {
    final codigo = await showDialog<String>(
      context: context,
      builder: (context) => const _DialogoDoCodigo(),
    );
    if (codigo == null || !mounted) return;
    final proximo = PassaporteExemplo.carimbos
        .where((c) => c.situacao == SituacaoDoCarimbo.proximo)
        .firstOrNull;
    if (proximo == null) return;
    context.pushReplacement(Rotas.carimboDe(proximo.id, peloQr: true));
  }

  @override
  Widget build(BuildContext context) {
    // A parte de cima é a câmera: sempre escura, com a paleta Noite.
    // O painel de baixo segue o tema do app.
    final temaDoApp = Theme.of(context);

    return Theme(
      data: TemaRota.noite,
      child: Builder(
        builder: (context) {
          final tema = Theme.of(context);
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Scaffold(
              backgroundColor: CoresRota.preto,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SafeArea(
                      bottom: false,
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
                            Row(
                              children: [
                                const BotaoVoltar(
                                  icone: Icons.close,
                                  rotulo: 'Fechar',
                                ),
                                const SizedBox(width: MedidasRota.espacoM),
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    child: Text(
                                      'Ler QR do painel',
                                      style: tema.textTheme.headlineMedium,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: MedidasRota.espacoG),
                            const Center(child: _Visor()),
                            const SizedBox(height: MedidasRota.espacoG),
                            Text(
                              'Aponte para o QR do painel da Rota da Luz na '
                              'cidade.',
                              textAlign: TextAlign.center,
                              style: tema.textTheme.titleLarge?.copyWith(
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Theme(
                    data: temaDoApp,
                    child: _PainelDeAjuda(
                      lanterna: _lanterna,
                      aoTrocarLanterna: () =>
                          setState(() => _lanterna = !_lanterna),
                      aoDigitarCodigo: _digitarCodigo,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Quadro da câmera com os cantos amarelos. Por enquanto mostra um QR de
/// exemplo no lugar da imagem da câmera.
class _Visor extends StatelessWidget {
  const _Visor();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Câmera. Aponte para o QR do painel.',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, limites) {
          final lado = limites.maxWidth.clamp(0.0, 272.0);
          return SizedBox.square(
            dimension: lado,
            child: CustomPaint(
              foregroundPainter: const _PintorCantos(CoresRota.amareloLuz),
              child: Container(
                margin: const EdgeInsets.all(3),
                color: const Color(0xFF2B2B2B),
                alignment: Alignment.center,
                child: QrDeExemplo(
                  cor: CoresRota.branco,
                  fundo: const Color(0xFF2B2B2B),
                  tamanho: lado * 0.55,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PintorCantos extends CustomPainter {
  const _PintorCantos(this.cor);

  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    const espessura = 7.0;
    final braco = size.width * 0.22;
    final traco = Paint()
      ..color = cor
      ..style = PaintingStyle.stroke
      ..strokeWidth = espessura
      ..strokeCap = StrokeCap.round;
    const m = espessura / 2;
    final l = size.width - m;
    final a = size.height - m;

    canvas
      ..drawPath(
        Path()
          ..moveTo(m, braco)
          ..lineTo(m, m)
          ..lineTo(braco, m),
        traco,
      )
      ..drawPath(
        Path()
          ..moveTo(l - braco + m, m)
          ..lineTo(l, m)
          ..lineTo(l, braco),
        traco,
      )
      ..drawPath(
        Path()
          ..moveTo(m, a - braco + m)
          ..lineTo(m, a)
          ..lineTo(braco, a),
        traco,
      )
      ..drawPath(
        Path()
          ..moveTo(l - braco + m, a)
          ..lineTo(l, a)
          ..lineTo(l, a - braco + m),
        traco,
      );
  }

  @override
  bool shouldRepaint(_PintorCantos antigo) => antigo.cor != cor;
}

/// Painel claro de baixo: quando usar, NFC, lanterna e digitar código.
class _PainelDeAjuda extends StatelessWidget {
  const _PainelDeAjuda({
    required this.lanterna,
    required this.aoTrocarLanterna,
    required this.aoDigitarCodigo,
  });

  final bool lanterna;
  final VoidCallback aoTrocarLanterna;
  final VoidCallback aoDigitarCodigo;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    const estreito = EdgeInsets.symmetric(horizontal: 12);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.margemTela,
            MedidasRota.espacoG,
            MedidasRota.margemTela,
            MedidasRota.espacoM,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Use só se o carimbo automático não chegou.',
                style: tema.textTheme.headlineSmall,
              ),
              const SizedBox(height: MedidasRota.espacoP),
              Text(
                'A leitura também confere a sua localização.',
                style: tema.textTheme.bodyMedium?.copyWith(color: p.texto),
              ),
              const SizedBox(height: MedidasRota.espacoM),
              Row(
                children: [
                  const Icon(Icons.nfc, size: 28),
                  const SizedBox(width: MedidasRota.espacoP + 4),
                  Expanded(
                    child: Text(
                      'Ou encoste o celular no painel (NFC)',
                      style: tema.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MedidasRota.espacoM),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      toggled: lanterna,
                      child: OutlinedButton.icon(
                        key: const ValueKey('botao-lanterna'),
                        onPressed: aoTrocarLanterna,
                        style: OutlinedButton.styleFrom(
                          padding: estreito,
                          backgroundColor: lanterna ? p.destaque : null,
                          foregroundColor: lanterna
                              ? p.textoSobreDestaque
                              : null,
                          side: BorderSide(
                            color: lanterna ? CoresRota.tinta : p.borda,
                            width: MedidasRota.borda,
                          ),
                        ),
                        icon: Icon(
                          lanterna
                              ? Icons.flashlight_on
                              : Icons.flashlight_on_outlined,
                          size: 26,
                        ),
                        label: FittedBox(
                          child: Text(
                            lanterna ? 'Lanterna ligada' : 'Lanterna',
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: MedidasRota.espacoM),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: aoDigitarCodigo,
                      style: OutlinedButton.styleFrom(padding: estreito),
                      child: const FittedBox(child: Text('Digitar código')),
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

/// Caixa para digitar o código impresso embaixo do QR do painel.
class _DialogoDoCodigo extends StatefulWidget {
  const _DialogoDoCodigo();

  @override
  State<_DialogoDoCodigo> createState() => _DialogoDoCodigoState();
}

class _DialogoDoCodigoState extends State<_DialogoDoCodigo> {
  final _controlador = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  void _confirmar() {
    final codigo = _controlador.text.trim();
    if (codigo.length < 4) {
      setState(() => _erro = 'Digite o código que está embaixo do QR.');
      return;
    }
    Navigator.of(context).pop(codigo.toUpperCase());
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);

    return AlertDialog(
      backgroundColor: p.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
        side: BorderSide(color: p.borda, width: MedidasRota.borda),
      ),
      title: Text('Código do painel', style: tema.textTheme.headlineSmall),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Está escrito embaixo do QR, ex.: PRB-0418.',
            style: tema.textTheme.bodyLarge,
          ),
          const SizedBox(height: MedidasRota.espacoM),
          Semantics(
            label: 'Código do painel',
            child: TextField(
              key: const ValueKey('campo-codigo-painel'),
              controller: _controlador,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              style: TipografiaRota.mono.copyWith(color: p.texto),
              onSubmitted: (_) => _confirmar(),
              decoration: InputDecoration(errorText: _erro, errorMaxLines: 3),
            ),
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      actions: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(onPressed: _confirmar, child: const Text('Confirmar')),
            const SizedBox(height: MedidasRota.espacoP),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ],
    );
  }
}
