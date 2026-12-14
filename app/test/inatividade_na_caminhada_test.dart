import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/verificacao_api.dart';
import 'package:rota_da_luz/inatividade/verificacao.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/sos/tela_pedir_ajuda.dart';
import 'package:rota_da_luz/tema/tema.dart';

import 'cliente_da_sessao_test.dart' show par;
import 'pacote_exemplo.dart' as exemplo;
import 'ponto_test.dart' show leitura;

class _Caminhada extends Caminhada {
  _Caminhada(super.sessao, super.cliente, DateTime Function() agora) {
    final inicio = agora();
    verificacao = VerificacaoLocal(
      posicao,
      () => pacote,
      agora: agora,
      instante: () => agora().difference(inicio),
    );
  }

  @override
  late final VerificacaoLocal verificacao;

  @override
  void dispose() {
    verificacao.dispose();
    super.dispose();
  }
}

void main() {
  const nome = 'Perguntar se estou bem nesta caminhada';
  const mensagem =
      'Você não respondeu. Este aviso ficou no celular. Ninguém foi avisado pelo app.';
  late _Caminhada app;
  late GoRouter router;
  late int amostras, permissao;
  late bool sinal;
  Completer<void>? bloqueio;

  Future<void> tocar(WidgetTester tester, String texto) async {
    final alvo = find.text(texto);
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  Future<void> abrir(WidgetTester tester, {bool apoio = true}) async {
    final agora = tester.binding.clock.now;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var chamadas = 0;
    final api = ClienteApi(
      clienteHttp: MockClient((_) async {
        chamadas++;
        fail('Não deve usar a rede');
      }),
    );
    final sessao = Sessao(cofre: CofreNaMemoria(), credenciais: par(1));
    final cliente = ClienteDaSessao(api: api, sessao: sessao);
    final dados = jsonDecode(exemplo.pacote()) as Json;
    (dados['route'] as Json)['provisional'] = false;
    ((dados['pois'] as List).single as Json)['provisional'] = !apoio;
    app = _Caminhada(sessao, cliente, agora)
      ..progresso = Progresso(Pacote.ler(jsonEncode(dados), 'v1'));
    permissao = 2;
    amostras = 0;
    sinal = true;
    bloqueio = null;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator_updates'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (chamada) async {
        switch (chamada.method) {
          case 'checkPermission':
            return permissao;
          case 'isLocationServiceEnabled':
            return true;
          case 'getCurrentPosition':
            amostras++;
            if (!sinal) throw PlatformException(code: 'sem GPS');
            await Future<void>.delayed(const Duration(milliseconds: 1));
            await bloqueio?.future;
            return leitura(agora(), longitude: 0.01).toJson();
          default:
            fail(chamada.method);
        }
      },
    );
    app.didChangeAppLifecycleState(AppLifecycleState.resumed);
    router = criarRoteador(
      caminhada: app,
      previa: null,
      localInicial: Rotas.caminho,
      verificacao: VerificacaoApi(api),
      sessao: sessao,
      clienteDaSessao: cliente,
    );
    addTearDown(() {
      router.dispose();
      app.dispose();
      api.fechar();
      sessao.dispose();
      expect(chamadas, 0);
    });
    await tester.pumpWidget(
      MaterialApp.router(theme: TemaRota.sol, routerConfig: router),
    );
    await tester.pumpAndSettle();
    await tocar(tester, 'Iniciar caminhada');
    expect(app.verificacao.ativa, isFalse);
    expect(amostras, 0);
    if (apoio) {
      await tocar(tester, nome);
      expect(app.verificacao.ativa, isTrue);
      expect(app.posicao.compartilhando, isFalse);
    }
  }

  testWidgets(
    'parada com o GPS do mapa em silêncio: 2 h, 15 min, só aviso local',
    (tester) async {
      await abrir(tester);
      await tester.pump(const Duration(minutes: 119));
      expect(find.text('Tudo bem?'), findsNothing);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('Tudo bem?'), findsOneWidget);
      expect(find.text('15:00'), findsOneWidget);
      expect(amostras, 121);
      await tester.pump(const Duration(seconds: 28));
      expect(find.text('14:32'), findsOneWidget);
      await tester.pump(const Duration(minutes: 14, seconds: 32));
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text(mensagem), findsNothing);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text(mensagem), findsOneWidget);
      expect(app.sos.pedido, isNull);
      expect(app.sos.posicao, isNull);
      expect(app.progresso!.gps, isNull);
      await tocar(tester, 'Preciso de ajuda');
      expect(find.byType(TelaPedirAjuda), findsOneWidget);
      expect(find.text('193'), findsOneWidget);
      expect(app.sos.pedido, isNull);
      final antes = amostras;
      await tester.pump(const Duration(hours: 3));
      expect(amostras, antes);
      expect(find.byType(TelaPedirAjuda), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Tudo bem?'), findsNothing);
      await tocar(tester, nome);
      expect(app.verificacao.ativa, isFalse);
    },
  );

  testWidgets(
    'descanso exige mais 1 h da mesma parada; voltar reinicia a contagem',
    (tester) async {
      await abrir(tester);
      await tester.tap(find.byKey(const ValueKey('aba-Mapa')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(hours: 2));
      await tocar(tester, 'Estou descansando · perguntar em 1 h');
      expect(find.text('Tudo bem?'), findsNothing);
      await tester.pump(const Duration(minutes: 59));
      expect(find.text('Tudo bem?'), findsNothing);
      await tester.pump(const Duration(minutes: 2));
      expect(find.text('Tudo bem?'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Tudo bem?'), findsNothing);
      expect(find.byTooltip('Minha posição'), findsOneWidget);
      await tester.pump(const Duration(minutes: 119));
      expect(find.text('Tudo bem?'), findsNothing);
      await tester.pump(const Duration(minutes: 2));
      await tocar(tester, 'Estou bem');
      expect(find.byType(BotaoSos), findsOneWidget);
      app.posicao.encerrar();
      await tester.pump();
      expect(app.verificacao.ativa, isFalse);
    },
  );

  testWidgets(
    'bloqueio, sinal perdido, troca de sessão e SOS não reaproveitam contagem',
    (tester) async {
      await abrir(tester);
      await tester.pump(const Duration(hours: 2));
      expect(find.text('Tudo bem?'), findsOneWidget);
      app.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await tester.pump(const Duration(minutes: 16));
      expect(find.text('Tudo bem?'), findsNothing);
      expect(amostras, 121);
      app.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 119));
      expect(find.text('Tudo bem?'), findsNothing);
      sinal = false;
      await tester.pump(const Duration(minutes: 2));
      expect(find.text('Verificação pausada: aguardando GPS'), findsOneWidget);
      sinal = true;
      await tester.pump(const Duration(minutes: 119));
      await tester.tap(find.byType(BotaoSos));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 3));
      expect(find.byType(TelaPedirAjuda), findsOneWidget);
      expect(app.verificacao.pergunta, isFalse);
      router.pop();
      await tester.pumpAndSettle();
      await app.sessao.abrir(par(2));
      await tester.pumpAndSettle();
      expect(app.verificacao.ativa, isFalse);
    },
  );

  testWidgets(
    'sem apoio oficial a opção fica indisponível, sem bloquear o SOS',
    (tester) async {
      await abrir(tester, apoio: false);
      expect(find.textContaining('não contém apoios oficiais'), findsOneWidget);
      expect(find.text(nome), findsNothing);
      expect(find.byType(BotaoSos), findsOneWidget);
    },
  );

  testWidgets('ignora leitura tardia e perde a adesão ao revogar a permissão', (
    tester,
  ) async {
    await abrir(tester);
    bloqueio = Completer<void>();
    await tester.pump(const Duration(minutes: 1));
    await tocar(tester, nome);
    bloqueio!.complete();
    await tester.pump();
    expect(app.verificacao.ativa, isFalse);
    expect(app.verificacao.aguardandoGps, isTrue);
    await tocar(tester, nome);
    permissao = 0;
    await tester.pump(const Duration(minutes: 1));
    expect(app.verificacao.ativa, isFalse);
    expect(app.posicao.caminhada, isNotNull);
  });

  testWidgets('permissão revogada durante a leitura cancela a adesão', (
    tester,
  ) async {
    await abrir(tester);
    bloqueio = Completer<void>();
    await tester.pump(const Duration(minutes: 1));
    permissao = 0;
    bloqueio!.complete();
    await tester.pump();
    expect(app.verificacao.ativa, isFalse);
    expect(app.verificacao.aguardandoGps, isTrue);
  });

  testWidgets('uma nova versão da rota também interrompe a pergunta', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pump(const Duration(hours: 2));
    expect(find.text('Tudo bem?'), findsOneWidget);
    app.progresso = Progresso(
      Pacote.ler(jsonEncode(app.pacote!.dados), 'outra'),
    );
    await tester.pump();
    expect(app.verificacao.ativa, isFalse);
    expect(find.text('Tudo bem?'), findsNothing);
    expect(app.posicao.caminhada, isNull);
  });

  testWidgets('voltar na etapa fecha só a pergunta e preserva a navegação', (
    tester,
  ) async {
    await abrir(tester);
    router.go(Rotas.etapa(1));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(hours: 2));
    expect(find.text('Tudo bem?'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Tudo bem?'), findsNothing);
    expect(find.text('Etapa 1'), findsOneWidget);
    app.posicao.encerrar();
    await tester.pump();
  });

  testWidgets('a aproximação de um apoio pelo GPS do mapa fecha a pergunta', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pump(const Duration(hours: 2));
    expect(find.text('Tudo bem?'), findsOneWidget);
    final dados = leitura(
      tester.binding.clock.now(),
      longitude: 0.0001,
    ).toJson();
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter.baseflow.com/geolocator_updates',
      const StandardMethodCodec().encodeSuccessEnvelope(dados),
      null,
    );
    await tester.pumpAndSettle();
    expect(app.progresso!.gps, isNotNull);
    expect(find.text('Tudo bem?'), findsNothing);
    await tester.pump(const Duration(minutes: 16));
    expect(find.text(mensagem), findsNothing);
    app.posicao.encerrar();
    await tester.pump();
  });
}
