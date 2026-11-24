import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/linha_com_icone.dart';
import '../../componentes/numeros_de_emergencia.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';
import 'dados_de_exemplo.dart';

/// Pergunta "Tudo bem?" quando o peregrino fica parado muito tempo longe
/// de um ponto de apoio. Se ninguém responder até o fim da contagem, o
/// contato de emergência é avisado.
///
/// Só visual: a contagem corre, mas nada é enviado quando chega a zero.
/// Quem abre esta tela é a detecção de parada, que entra numa próxima
/// entrega; por enquanto ela só abre pelo endereço [Rotas.tudoBem].
class TelaTudoBem extends StatefulWidget {
  const TelaTudoBem({
    super.key,
    this.prazo = const Duration(minutes: 15),
    this.paradoHa = const Duration(hours: 2),
  });

  /// Tempo para responder antes de avisar o contato.
  final Duration prazo;

  /// Há quanto tempo a pessoa está no mesmo lugar.
  final Duration paradoHa;

  @override
  State<TelaTudoBem> createState() => _TelaTudoBemState();
}

class _TelaTudoBemState extends State<TelaTudoBem> {
  late Duration _restante = widget.prazo;
  Timer? _relogio;

  @override
  void initState() {
    super.initState();
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _restante -= const Duration(seconds: 1));
      if (_restante <= Duration.zero) _relogio?.cancel();
    });
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  String get _contagem {
    final minutos = _restante.inMinutes.toString().padLeft(2, '0');
    final segundos = (_restante.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutos:$segundos';
  }

  String get _paradoHa {
    final horas = widget.paradoHa.inHours;
    if (horas >= 1) return horas == 1 ? '1 hora' : '$horas horas';
    return '${widget.paradoHa.inMinutes} minutos';
  }

  void _responder(String aviso) {
    final mensageiro = ScaffoldMessenger.of(context);
    context.pop();
    mensageiro
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(aviso)));
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;
    final cor = p.textoSobreCartaoDestaque;
    final escuro = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: p.cartaoDestaque,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.margemTela,
                MedidasRota.espacoGG + 8,
                MedidasRota.margemTela,
                MedidasRota.espacoM,
              ),
              sliver: SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Bolinha(
                        fundo: escuro ? p.destaque : p.texto,
                        cor: escuro ? p.textoSobreDestaque : p.destaque,
                        icone: Icons.schedule,
                        tamanho: 76,
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoG),
                    Semantics(
                      header: true,
                      child: Text(
                        'Tudo bem,\n${ExemploSos.primeiroNome}?',
                        style: textos.displayLarge?.copyWith(color: cor),
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoM),
                    Text(
                      'Você está no mesmo lugar há $_paradoHa, longe de um '
                      'ponto de apoio.',
                      style: textos.titleMedium?.copyWith(
                        color: cor,
                        fontWeight: TipografiaRota.negrito,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoG),
                    _CartaoContagem(contagem: _contagem),
                    const Spacer(),
                    const SizedBox(height: MedidasRota.espacoG),
                    FilledButton.icon(
                      onPressed: () =>
                          _responder('Que bom! Seguimos com você no caminho.'),
                      icon: const Icon(Icons.check, size: 30),
                      label: const Text('Estou bem'),
                    ),
                    const SizedBox(height: MedidasRota.espacoM - 4),
                    BotaoVermelho(
                      rotulo: 'Preciso de ajuda',
                      aoTocar: () => context.pushReplacement(Rotas.sos),
                    ),
                    const SizedBox(height: MedidasRota.espacoM - 4),
                    OutlinedButton(
                      onPressed: () => _responder(
                        'Bom descanso. Perguntamos de novo em 1 hora.',
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: cor,
                        side: BorderSide(
                          color: escuro ? p.borda : CoresRota.tinta,
                          width: MedidasRota.borda,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: MedidasRota.espacoP,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Estou descansando · perguntar em 1 h',
                          style: textos.titleMedium?.copyWith(color: cor),
                        ),
                      ),
                    ),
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

class _CartaoContagem extends StatelessWidget {
  const _CartaoContagem({required this.contagem});

  final String contagem;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final estilo = Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontSize: 17, height: 1.4);

    return Container(
      padding: const EdgeInsets.fromLTRB(
        MedidasRota.espacoG - 4,
        MedidasRota.espacoM,
        MedidasRota.espacoG - 4,
        MedidasRota.espacoM,
      ),
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
        border: Border.all(color: p.borda, width: MedidasRota.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Se não responder em', style: estilo),
          Text(
            contagem,
            key: const ValueKey('contagem'),
            semanticsLabel: '$contagem minutos para responder',
            style: TipografiaRota.mono.copyWith(
              fontSize: 60,
              height: 1.15,
              color: p.texto,
              letterSpacing: 0,
            ),
          ),
          Text(
            'avisamos o ${ExemploSos.contato} por SMS, com a sua posição.',
            style: estilo,
          ),
        ],
      ),
    );
  }
}
