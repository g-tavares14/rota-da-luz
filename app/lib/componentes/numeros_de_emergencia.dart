import 'package:material_ui/material_ui.dart';

import 'package:url_launcher/url_launcher.dart';

import '../tema/tema.dart';

/// Números de emergência do Brasil que o app oferece para ligar.
enum ServicoDeEmergencia {
  bombeiros('193', 'Bombeiros'),
  samu('192', 'SAMU'),
  policia('190', 'Polícia');

  const ServicoDeEmergencia(this.numero, this.nome);

  final String numero;
  final String nome;
}

/// Abre o discador. Se ele não existir, mantém o número visível.
Future<void> ligarPara(
  BuildContext context,
  ServicoDeEmergencia servico,
) async {
  try {
    if (await launchUrl(
      Uri(scheme: 'tel', path: servico.numero),
      mode: LaunchMode.externalApplication,
    )) {
      return;
    }
  } on Exception {
    // O aparelho pode não ter telefonia.
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          'Não foi possível abrir o telefone. '
          'Disque ${servico.numero} (${servico.nome}) no telefone.',
        ),
      ),
    );
}

/// Os três números lado a lado: 193, 192 e 190.
///
/// Na tela de pedir ajuda ficam com contorno; depois do alerta enviado
/// ficam preenchidos de preto, para chamar mais atenção.
class NumerosDeEmergencia extends StatelessWidget {
  const NumerosDeEmergencia({super.key, this.preenchidos = false});

  final bool preenchidos;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, servico) in ServicoDeEmergencia.values.indexed) ...[
          if (i > 0) const SizedBox(width: MedidasRota.espacoP + 2),
          Expanded(
            child: _BotaoDeNumero(servico: servico, preenchido: preenchidos),
          ),
        ],
      ],
    );
  }
}

class _BotaoDeNumero extends StatelessWidget {
  const _BotaoDeNumero({required this.servico, required this.preenchido});

  final ServicoDeEmergencia servico;
  final bool preenchido;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;
    final fundo = preenchido ? p.texto : p.superficie;
    final cor = preenchido ? p.fundo : p.texto;

    Future<void> abrirTelefone() => ligarPara(context, servico);

    return Semantics(
      button: true,
      onTap: abrirTelefone,
      label: 'Ligar ${servico.numero}, ${servico.nome}',
      excludeSemantics: true,
      child: Material(
        key: ValueKey('ligar-${servico.numero}'),
        color: fundo,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          side: BorderSide(color: p.borda, width: MedidasRota.borda),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: abrirTelefone,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: MedidasRota.espacoP,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    servico.numero,
                    style: TipografiaRota.mono.copyWith(
                      fontSize: 30,
                      height: 1.1,
                      letterSpacing: 0,
                      color: cor,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      servico.nome,
                      style: textos.titleSmall?.copyWith(color: cor),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão vermelho para ligar, ex.: "Ligar 192 · SAMU".
class BotaoLigar extends StatelessWidget {
  const BotaoLigar({super.key, required this.servico});

  final ServicoDeEmergencia servico;

  @override
  Widget build(BuildContext context) {
    return BotaoVermelho(
      rotulo: 'Ligar ${servico.numero} · ${servico.nome}',
      icone: Icons.phone_outlined,
      aoTocar: () => ligarPara(context, servico),
    );
  }
}

/// Botão principal vermelho, só para SOS e emergência
/// (ex.: "Preciso de ajuda").
class BotaoVermelho extends StatelessWidget {
  const BotaoVermelho({
    super.key,
    required this.rotulo,
    required this.aoTocar,
    this.icone,
  });

  final String rotulo;
  final IconData? icone;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final icone = this.icone;
    final contorno = Theme.of(context).brightness == Brightness.light
        ? CoresRota.tinta
        : CoresRota.branco;

    return FilledButton(
      onPressed: aoTocar,
      style: FilledButton.styleFrom(
        backgroundColor: p.sos,
        foregroundColor: p.textoSobreSos,
        side: BorderSide(color: contorno, width: MedidasRota.borda),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icone != null) ...[
            Icon(icone, size: 28),
            const SizedBox(width: MedidasRota.espacoM - 4),
          ],
          Flexible(child: Text(rotulo, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
