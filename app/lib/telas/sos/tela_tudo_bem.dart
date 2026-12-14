import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/icone_e_texto.dart';
import '../../componentes/numeros_de_emergencia.dart';
import '../../inatividade/verificacao.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Só a caminhada pode abrir uma pergunta real. Um link para /tudo-bem
/// mostra a prévia sem iniciar contagem, GPS ou adesão.
class TelaTudoBem extends StatefulWidget {
  const TelaTudoBem({super.key, this.verificacao});

  final VerificacaoLocal? verificacao;

  @override
  State<TelaTudoBem> createState() => _TelaTudoBemState();
}

class _TelaTudoBemState extends State<TelaTudoBem> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        widget.verificacao?.mostrarPergunta();
      }
    });
  }

  void _responder({bool descanso = false}) {
    final verificacao = widget.verificacao;
    if (verificacao != null) {
      verificacao.responder(descanso: descanso);
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(Rotas.caminho);
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            !descanso
                ? 'Que bom! Seguimos com você no caminho.'
                : verificacao == null
                ? 'Prévia encerrada. Nenhuma verificação foi iniciada.'
                : 'Bom descanso. Se a parada continuar, perguntamos de novo em 1 hora.',
          ),
        ),
      );
  }

  void _ajuda() {
    final verificacao = widget.verificacao;
    if (verificacao == null) {
      context.pushReplacement(Rotas.sos);
    } else {
      verificacao.responder();
      context.push(Rotas.sos);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;
    final cor = p.textoSobreCartaoDestaque;
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final verificacao = widget.verificacao;
    return Scaffold(
      backgroundColor: p.cartaoDestaque,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(MedidasRota.margemTela),
        child: BotaoVermelho(rotulo: 'Preciso de ajuda', aoTocar: _ajuda),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(MedidasRota.margemTela),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Bolinha(
                fundo: escuro ? p.destaque : p.texto,
                cor: escuro ? p.textoSobreDestaque : p.destaque,
                icone: Icons.schedule,
                tamanho: 64,
              ),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            Semantics(
              header: true,
              child: Text(
                'Tudo bem?',
                style: textos.displayLarge?.copyWith(color: cor),
              ),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            Text(
              verificacao == null
                  ? 'Prévia · Após 2 horas parado longe de um apoio, o app pode fazer esta pergunta.'
                  : 'O GPS indica uma parada prolongada longe de um ponto de apoio.',
              style: textos.titleMedium?.copyWith(color: cor, height: 1.4),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            _CartaoContagem(verificacao),
            const SizedBox(height: MedidasRota.espacoG),
            FilledButton.icon(
              onPressed: _responder,
              icon: const Icon(Icons.check, size: 30),
              label: const Text('Estou bem'),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            OutlinedButton(
              onPressed: () => _responder(descanso: true),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: cor,
                side: BorderSide(
                  color: escuro ? p.borda : CoresRota.tinta,
                  width: MedidasRota.borda,
                ),
              ),
              child: const Text(
                'Estou descansando · perguntar em 1 h',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartaoContagem extends StatelessWidget {
  const _CartaoContagem(this.verificacao);
  final VerificacaoLocal? verificacao;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final estilo = Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontSize: 17, height: 1.4);
    final restante = verificacao?.restante ?? const Duration(minutes: 15);
    final segundos = (restante.inMilliseconds / 1000).ceil();
    final minutos = (segundos ~/ 60).toString().padLeft(2, '0');
    final resto = (segundos % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.all(MedidasRota.espacoM),
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
        border: Border.all(color: p.borda, width: MedidasRota.borda),
      ),
      child: verificacao?.aviso == true
          ? Semantics(
              liveRegion: true,
              child: Text(
                'Você não respondeu. Este aviso ficou no celular. Ninguém foi avisado pelo app.',
                style: estilo,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tempo para responder', style: estilo),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$minutos:$resto',
                    key: const ValueKey('contagem'),
                    semanticsLabel: '$minutos minutos e $resto segundos',
                    style: TipografiaRota.mono.copyWith(
                      fontSize: 60,
                      height: 1.15,
                      color: p.texto,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                Text(
                  segundos == 0
                      ? 'Aguardando confirmação do GPS. Ninguém foi avisado.'
                      : 'Sem resposta, o aviso fica só no celular. O app não aciona o SOS.',
                  style: estilo,
                ),
              ],
            ),
    );
  }
}
