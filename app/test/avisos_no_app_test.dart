import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/verificacao_api.dart';
import 'package:rota_da_luz/avisos/avisos_da_rota.dart';
import 'package:rota_da_luz/avisos/banco_de_avisos.dart';
import 'package:rota_da_luz/componentes/aviso_de_alerta.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/rota/geometria_da_rota.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/tema/tema.dart';

import 'avisos_exemplo.dart';

class _Percurso extends Caminhada {
  _Percurso(super.sessao, super.cliente);

  void mover(double longitude) {
    progresso!.atualizar(PontoGeo(0, longitude), 5);
    notifyListeners();
  }

  void trocarEtapas() {
    progresso = Progresso(rotaDeTeste(mudarDestino: 6));
    notifyListeners();
  }
}

void main() {
  late _Percurso app;
  late ClienteApi api;
  late GoRouter router;
  late int pedidos;
  late DateTime agora;
  late Future<http.Response> Function() enviar;
  final clima = find.text('Clima · Chuva forte');
  http.Response ok(Json dados) =>
      http.Response.bytes(utf8.encode(jsonEncode(dados)), 200);

  Future<void> montar(
    WidgetTester tester, {
    String inicio = Rotas.caminho,
    Json? cache,
    bool offline = false,
    bool noite = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    pedidos = 0;
    agora = consulta;
    enviar = () async =>
        offline ? throw http.ClientException('sem sinal') : ok(resposta());
    final sessao = Sessao(cofre: CofreNaMemoria());
    api = ClienteApi(
      clienteHttp: MockClient((pedido) {
        pedidos++;
        expectSync(pedido.url.path, '/v1/route/notices');
        return enviar();
      }),
    );
    final banco = BancoDeAvisos.naMemoria();
    if (cache != null) {
      await banco.salvar(cache, consulta.subtract(const Duration(minutes: 10)));
    }
    final cliente = ClienteDaSessao(api: api, sessao: sessao);
    app = _Percurso(sessao, cliente)
      ..progresso = Progresso(rotaDeTeste())
      ..avisos = AvisosDaRota(banco, api, relogio: () => agora);
    await app.avisos!.atualizar();
    router = criarRoteador(
      caminhada: app,
      previa: null,
      localInicial: inicio,
      verificacao: VerificacaoApi(api),
      sessao: sessao,
      clienteDaSessao: cliente,
    );
    addTearDown(() {
      router.dispose();
      app.dispose();
      api.fechar();
      sessao.dispose();
    });
    await tester.pumpWidget(
      MaterialApp.router(
        theme: noite ? TemaRota.noite : TemaRota.sol,
        routerConfig: router,
        builder: (context, filho) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(noite ? 1.6 : 1)),
          child: filho!,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String texto) async {
    final alvo = find.text(texto);
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'sem GPS consulta todas as etapas, abre detalhe e SOS sem sessão',
    (tester) async {
      await montar(tester);
      expect(find.textContaining('Etapa 1 de'), findsNothing);
      expect(clima, findsNothing);
      expect(find.textContaining('Sem posição.'), findsOneWidget);
      await tocar(tester, 'Etapas com avisos');
      expect(clima, findsOneWidget);
      expect(
        find.textContaining('Válido até 14/12 às 20:00 (Brasília)'),
        findsOneWidget,
      );
      expect(find.text('Etapa 4 · Vila 4 → Vila 5'), findsNothing);
      expect(find.text('Etapa 5 · Vila 5 → Vila 6'), findsOneWidget);
      await tocar(tester, 'Etapa 6 · Vila 6 → Vila 7');
      expect(clima, findsOneWidget);
      expect(find.text('Etapa 6'), findsOneWidget);
      await tester.tap(find.byType(BotaoSos));
      await tester.pumpAndSettle();
      expect(find.text('193'), findsOneWidget);
      expect(pedidos, 1);
      app.avisos!.primeiroPlano(false);
    },
  );

  testWidgets(
    'GPS troca a etapa localmente e a troca do pacote revalida o aviso inteiro',
    (tester) async {
      await montar(tester);
      for (final (lon, n) in [
        (0.0005, 4),
        (0.00065, 5),
        (0.00072, 6),
        (0.001, 7),
      ]) {
        app.mover(lon);
        await tester.pumpAndSettle();
        expect(find.text('Etapa $n de 7'), findsOneWidget);
        expect(clima, n == 5 || n == 6 ? findsOneWidget : findsNothing);
      }
      router.go(Rotas.etapa(5));
      await tester.pumpAndSettle();
      expect(clima, findsOneWidget);
      app.trocarEtapas();
      await tester.pumpAndSettle();
      expect(clima, findsNothing);
      expect(find.text('Verificar pacote'), findsOneWidget);
      expect(pedidos, 1);
      app.avisos!.primeiroPlano(false);
    },
  );

  testWidgets(
    'sem cópia distingue erro de lista vazia e permite consulta manual',
    (tester) async {
      await montar(tester, inicio: Rotas.avisos, offline: true);
      expect(
        find.text('Não foi possível consultar os avisos.'),
        findsOneWidget,
      );
      expect(find.textContaining('Nenhum aviso'), findsNothing);
      enviar = () async => ok(resposta(avisos: []));
      await tocar(tester, 'Atualizar avisos');
      expect(find.text('Nenhum aviso ativo.'), findsOneWidget);
      expect(
        find.textContaining('Última consulta: 14/12 às 12:00'),
        findsOneWidget,
      );
      expect(pedidos, 2);
      app.avisos!.primeiroPlano(false);
    },
  );

  testWidgets('reabre offline, vence na tela e na retomada antes da resposta', (
    tester,
  ) async {
    final dois = resposta(
      avisos: [
        publicacao(fim: '2026-12-14T15:00:10Z'),
        publicacao(tipo: 'closure', fim: '2026-12-14T15:00:20Z')
          ..['id'] = 'ab59a799-4138-4956-a4c6-0069311c131f'
          ..['title'] = 'Ponte em obras',
      ],
    );
    await montar(tester, inicio: Rotas.etapa(5), cache: dois, offline: true);
    expect(clima, findsOneWidget);
    expect(find.byType(AvisoDeAlerta), findsNWidgets(2));
    expect(find.textContaining('podem estar desatualizados'), findsOneWidget);
    expect(
      find.textContaining('Última consulta: 14/12 às 11:50'),
      findsOneWidget,
    );
    agora = consulta.add(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 10));
    expect(clima, findsNothing);
    expect(find.text('Trecho fechado · Ponte em obras'), findsOneWidget);
    expect(pedidos, 1);
    final pendente = Completer<http.Response>();
    enviar = () => pendente.future;
    app.didChangeAppLifecycleState(AppLifecycleState.paused);
    agora = consulta.add(const Duration(seconds: 20));
    app.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byType(AvisoDeAlerta), findsNothing);
    expect(pedidos, 2);
    pendente.complete(ok(resposta(avisos: [])));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Nenhum aviso ativo nesta etapa'),
      findsOneWidget,
    );
    app.avisos!.primeiroPlano(false);
  });

  testWidgets('Noite, texto ampliado, semântica, texto literal e atalhos', (
    tester,
  ) async {
    final dados = resposta(
      avisos: [
        publicacao(tipo: 'closure')..['title'] = 'Ponte interditada',
        publicacao(tipo: 'detour')
          ..['id'] = 'ab59a799-4138-4956-a4c6-0069311c131f'
          ..['message'] = '<b>Rua lateral</b>',
        publicacao(tipo: 'general')
          ..['id'] = '09705d61-f644-4142-aee9-b1128ae9db4f'
          ..['message'] = 'Texto geral',
      ],
    );
    await montar(
      tester,
      inicio: Rotas.etapa(6),
      cache: dados,
      offline: true,
      noite: true,
    );
    final titulo = find.text('Trecho fechado · Ponte interditada');
    await tester.ensureVisible(titulo);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.block), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Trecho fechado · Ponte interditada')),
      findsOneWidget,
    );
    expect(
      find.textContaining('<b>Rua lateral</b>', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Texto geral', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(BotaoSos).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    app.avisos!.primeiroPlano(false);
  });
}
