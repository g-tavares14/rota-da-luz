import 'dart:async';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../componentes/botao_segurar.dart';
import '../componentes/numeros_de_emergencia.dart';
import '../navegacao/rotas.dart';
import 'alerta.dart';
import 'sms.dart';

class TelaPedirAjuda extends StatefulWidget {
  const TelaPedirAjuda(this.sos, {super.key, this.abrirSms = prepararSms});
  final AlertaSos sos;
  final Future<bool> Function(String, String) abrirSms;

  @override
  State<TelaPedirAjuda> createState() => _TelaPedirAjudaState();
}

class _TelaPedirAjudaState extends State<TelaPedirAjuda> {
  AlertaSos get sos => widget.sos;
  late final Timer _relogio;
  bool get _visivel =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    unawaited(_sensores());
    _relogio = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_visivel) return;
      setState(() {});
      unawaited(_sensores());
      unawaited(sos.atualizar());
    });
  }

  @override
  void dispose() {
    _relogio.cancel();
    super.dispose();
  }

  Future<void> _sensores({bool solicitar = false}) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final alerta = sos;
    final conta = alerta.sessao.credenciais?.contaId;
    unawaited(_bateria(alerta));
    try {
      var permissao = await Geolocator.checkPermission();
      if (solicitar && permissao == LocationPermission.denied) {
        permissao = await Geolocator.requestPermission();
      }
      if (permissao != LocationPermission.always &&
          permissao != LocationPermission.whileInUse) {
        return;
      }
      final leitura = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (_visivel && conta == alerta.sessao.credenciais?.contaId) {
        alerta.receber(leitura);
      }
    } on Exception {
      // A falta de GPS não impede o SOS.
    }
  }

  Future<void> _bateria(AlertaSos alerta) async {
    try {
      alerta.bateria = await Battery().batteryLevel;
    } on Exception {
      alerta.bateria = null;
    }
  }

  Future<void> _confirmar() async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar pedido de ajuda?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar SOS'),
          ),
        ],
      ),
    );
    if (confirmado == true && _visivel) await _pedir();
  }

  Future<void> _pedir() async {
    if (sos.pedido != null || !_visivel) return;
    final tarefa = sos.pedir();
    final pedido = sos.pedido;
    await tarefa;
    if (!_visivel || pedido != sos.pedido || sos.registrado) return;
    final numero = sos.associacao ?? sos.contato;
    if (numero != null) await _sms(numero);
  }

  Future<void> _sms(String numero) async {
    final abriu = await widget.abrirSms(numero, sos.mensagem);
    if (!abriu && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível abrir o SMS. Copie a mensagem abaixo.',
          ),
        ),
      );
    }
  }

  String get _situacao {
    if (sos.enviando) return 'Tentando registrar o alerta…';
    if (sos.expirou) {
      return 'Prazo de 5 minutos encerrado. Faça um novo pedido se precisar.';
    }
    return switch (sos.estado) {
      'open' => 'Alerta registrado na associação',
      'acknowledged' => 'A equipe assumiu o atendimento',
      'closed' => 'Ocorrência encerrada',
      _ => 'Não foi possível confirmar o registro',
    };
  }

  List<Widget> _resultado() {
    final associacao = sos.associacao;
    final contato = sos.contato;
    return [
      Semantics(
        liveRegion: true,
        child: Text(_situacao, style: Theme.of(context).textTheme.titleLarge),
      ),
      if (sos.desatualizado) const Text('Não foi possível atualizar o alerta.'),
      if (sos.registrado)
        Text(switch (sos.avisoContato) {
          'pending' => 'Aviso ao contato pendente.',
          'accepted' => 'Aviso ao contato aceito pelo provedor.',
          'delivered' => 'Aviso entregue ao contato.',
          'simulated' => 'Aviso simulado. Nenhum SMS enviado ao contato.',
          'no_contact' => 'Sem contato cadastrado na associação.',
          _ => 'Envio ao contato sem confirmação.',
        }),
      if (!sos.enviando && !sos.expirou && sos.estado != 'closed') ...[
        const Text(
          'Confirme cada envio no aplicativo de mensagens. Ligações e SMS dependem de cobertura.',
        ),
        if (associacao != null && !sos.registrado)
          OutlinedButton(
            onPressed: () => _sms(associacao),
            child: Text('SMS à associação · $associacao'),
          ),
        if (contato != null && (contato != associacao || sos.registrado))
          OutlinedButton(
            onPressed: () => _sms(contato),
            child: Text('SMS ao contato · $contato'),
          ),
        SelectableText(sos.mensagem),
      ],
      if (!sos.enviando) ...[
        if (sos.pendente) ...[
          FilledButton(
            onPressed: sos.tentar,
            child: const Text('Tentar novamente'),
          ),
          const Text(
            'O app tenta de novo ao recuperar a conexão por até 5 minutos.',
          ),
        ],
        if (sos.estado != 'closed')
          const Text(
            'Limpar esta tela não encerra uma ocorrência na associação.',
          ),
        TextButton(
          onPressed: sos.limpar,
          child: Text(
            sos.pendente ? 'Parar tentativas' : 'Limpar e voltar ao botão SOS',
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pedir ajuda')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: sos,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              const Text(
                'Em risco imediato, ligue para o serviço de emergência.',
              ),
              const NumerosDeEmergencia(),
              OutlinedButton(
                onPressed: () => context.push(Rotas.primeirosSocorros),
                child: const Text('Primeiros socorros'),
              ),
              const Text('Associação · Plantão não confirmado'),
              if (sos.associacao == null)
                const Text('SMS à associação indisponível.'),
              if (sos.pedido == null) ...[
                const Text(
                  'O SOS compartilha posição e bateria disponíveis com a associação e pode avisar seu contato. Sem confirmação, prepare um SMS.',
                ),
                Center(
                  child: BotaoSegurar(
                    tamanho: 220,
                    aoCompletar: _pedir,
                    aoAtivar: _confirmar,
                  ),
                ),
                SelectableText(sos.local),
              ] else
                ..._resultado(),
              if (sos.posicao == null)
                TextButton(
                  onPressed: () => _sensores(solicitar: true),
                  child: const Text('Usar localização'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
