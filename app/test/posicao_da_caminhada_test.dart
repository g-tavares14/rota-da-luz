import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/fila/politica_de_repeticao.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:rota_da_luz/offline/telas.dart';
import 'package:rota_da_luz/posicao/posicao_da_caminhada.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/sos/alerta.dart';
import 'package:rota_da_luz/tema/tema.dart';

import 'cliente_da_sessao_test.dart'
    show agora, par, json, renovou, naoAutorizado;
import 'pacote_exemplo.dart';
import 'ponto_test.dart' show leitura;

class _Espera extends PoliticaDeRepeticao {
  @override
  Duration comRetryAfter(Duration retryAfter) => retryAfter;
  @override
  Duration exponencial(int tentativa) => const Duration(seconds: 2);
  @override
  Duration naVoltaDoSinal() => const Duration(seconds: 1);
}

Pacote _oficial() {
  final dados = jsonDecode(pacote()) as Json;
  (dados['route'] as Json)['provisional'] = false;
  return Pacote.ler(jsonEncode(dados), 'oficial');
}

Json _corpo(http.Request pedido) => jsonDecode(pedido.body) as Json;
Json _item(http.Request pedido) =>
    (_corpo(pedido)['items']! as List<Object?>).single! as Json;

http.Response _resultado(http.Request pedido, [String status = 'accepted']) =>
    json(200, {
      'results': [
        {'id': _item(pedido)['id'], 'status': status},
      ],
    });

void main() {
  late DateTime hora;
  late Sessao sessao;
  late ClienteDaSessao cliente;
  late PosicaoDaCaminhada posicao;
  late Pacote rota;
  late int permissao;
  late bool gpsLigado;
  late List<http.Request> pedidos;
  late Future<http.Response> Function(http.Request) responder;

  void aderir() {
    posicao.iniciar();
    posicao.autorizar(posicao.caminhada!);
  }

  void testar(String nome, Future<void> Function(WidgetTester) executar) {
    testWidgets(nome, (tester) async {
      hora = agora;
      permissao = 2;
      gpsLigado = true;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/geolocator'),
        (chamada) async =>
            chamada.method == 'checkPermission' ? permissao : gpsLigado,
      );
      pedidos = [];
      rota = _oficial();
      responder = (pedido) async => pedido.url.path.endsWith('/end')
          ? http.Response('', 204)
          : _resultado(pedido);
      final api = ClienteApi(
        endereco: Uri.parse('https://teste.local'),
        clienteHttp: MockClient((pedido) {
          pedidos.add(pedido);
          return responder(pedido);
        }),
      );
      sessao = Sessao(cofre: CofreNaMemoria(), credenciais: par(1));
      cliente = ClienteDaSessao(api: api, sessao: sessao, agora: () => hora);
      posicao =
          PosicaoDaCaminhada(
              sessao,
              cliente,
              () => rota,
              agora: () => hora,
              politica: _Espera(),
            )
            ..foco(true)
            ..gps(true);
      try {
        await executar(tester);
      } finally {
        posicao.dispose();
        api.fechar();
        sessao.dispose();
      }
    });
  }

  testar('sem autorização, com rota provisória ou sem GPS não envia', (
    tester,
  ) async {
    rota = Pacote.ler(pacote(), 'teste');
    posicao.iniciar();
    expect(posicao.caminhada, isNull);
    rota = _oficial();
    posicao.iniciar();
    posicao.receber(leitura(hora));
    posicao.gps(false);
    posicao.autorizar(posicao.caminhada!);
    posicao.gps(true);
    posicao.receber(leitura(hora));
    expect(posicao.compartilhando, isFalse);
    final antiga = posicao.caminhada!;
    await sessao.abrir(par(2));
    posicao.iniciar();
    posicao.autorizar(antiga);
    posicao.receber(leitura(hora));
    await sessao.sair();
    posicao.iniciar();
    expect(posicao.caminhada, isNull);
    await tester.pump(Duration.zero);
    expect(pedidos, isEmpty);
  });

  testar(
    'primeira amostra nova, precisa, e no máximo uma a cada cinco minutos',
    (tester) async {
      aderir();
      posicao.receber(leitura(hora.subtract(const Duration(seconds: 1))));
      hora = agora.add(const Duration(minutes: 1));
      for (final p in [
        leitura(hora.add(const Duration(seconds: 1))),
        leitura(hora.subtract(const Duration(seconds: 31))),
        leitura(hora, precisao: 0),
        leitura(hora, precisao: 41),
        leitura(hora, precisao: double.nan),
        leitura(hora, longitude: 181),
        leitura(hora, longitude: double.infinity),
      ]) {
        posicao.receber(p);
      }
      await tester.pump(Duration.zero);
      expect(pedidos, isEmpty);
      final leituraUtc = hora.subtract(const Duration(seconds: 30));
      posicao.receber(leitura(leituraUtc, precisao: 40, longitude: 0));
      expect(posicao.situacao, contains('aguardando envio'));
      await tester.pump(Duration.zero);
      expect(posicao.situacao, contains('recebida'));
      final pedido = pedidos.single;
      expect(pedido.url.path, '/v1/outbox');
      expect(pedido.headers['authorization'], 'Bearer rdl_at_1');
      final item = _item(pedido);
      expect(item, {
        'type': 'position',
        'id': matches(r'^[0-9a-f-]{14}7[0-9a-f-]{21}$'),
        'data': {
          'lat': 0,
          'lon': 0,
          'accuracy_m': 40,
          'walk_id': posicao.idParaSos('5f1c'),
        },
        'recorded_at': leituraUtc.toIso8601String(),
      });
      hora = hora.add(const Duration(minutes: 4, seconds: 59));
      posicao.receber(leitura(hora));
      await tester.pump(Duration.zero);
      expect(pedidos, hasLength(1));
      hora = hora.add(const Duration(seconds: 1));
      posicao.receber(leitura(hora));
      await tester.pump(Duration.zero);
      expect(pedidos, hasLength(2));
      expect(_item(pedidos.last)['id'], isNot(item['id']));
      expect(posicao.idParaSos('outra'), isNull);
    },
  );

  testar(
    'offline mantém apenas a última, repete o mesmo UUID e expira em dez minutos',
    (tester) async {
      responder = (_) async => throw http.ClientException('offline');
      aderir();
      posicao.receber(leitura(hora));
      await tester.pump(Duration.zero);
      hora = agora.add(const Duration(minutes: 5));
      posicao.receber(leitura(hora, longitude: -45));
      await tester.pump(Duration.zero);
      expect(pedidos, hasLength(2));
      expect((_item(pedidos.last)['data'] as Json)['lon'], -45);
      posicao.reconectar();
      hora = hora.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(pedidos.last.body, pedidos[1].body);
      expect(pedidos, hasLength(3));
      hora = hora.add(const Duration(minutes: 1));
      posicao.reconectar();
      await tester.pump(const Duration(minutes: 1));
      expect(pedidos, hasLength(3), reason: 'disjuntor após três falhas');
      hora = agora.add(const Duration(minutes: 15));
      posicao.reconectar();
      await tester.pump(const Duration(minutes: 10));
      expect(pedidos, hasLength(3));
      expect(posicao.situacao, contains('nova posição'));
    },
  );

  testar('pausa bloqueia o retry e exige revalidar GPS; revogação descarta', (
    tester,
  ) async {
    responder = (_) async => throw http.ClientException('offline');
    aderir();
    final id = posicao.idParaSos('5f1c');
    posicao.receber(leitura(hora));
    await tester.pump(Duration.zero);
    posicao.foco(false);
    posicao.reconectar();
    hora = agora.add(const Duration(minutes: 5));
    posicao.receber(leitura(hora));
    await tester.pump(const Duration(minutes: 5));
    posicao.foco(true);
    expect(posicao.situacao, contains('pausado'));
    posicao.reconectar();
    await tester.pump(const Duration(seconds: 5));
    expect(pedidos, hasLength(1));
    posicao.gps(false);
    expect(posicao.compartilhando, isFalse);
    posicao.gps(true);
    posicao.reconectar();
    await tester.pump(const Duration(minutes: 10));
    expect(pedidos, hasLength(2));
    expect(pedidos.last.url.path, '/v1/walks/$id/end');
    expect(_corpo(pedidos.last), isEmpty);
  });

  testar(
    'retoma com leitura nova e para localmente antes da resposta do servidor',
    (tester) async {
      aderir();
      final antigo = posicao.idParaSos('5f1c');
      posicao.foco(false);
      hora = agora.add(const Duration(seconds: 3));
      posicao.foco(true);
      posicao.gps(true);
      posicao.receber(leitura(agora));
      await tester.pump(Duration.zero);
      expect(pedidos, isEmpty);
      final espera = Completer<http.Response>();
      responder = (pedido) async => pedido.url.path.endsWith('/end')
          ? http.Response('', 204)
          : espera.future;
      posicao.receber(leitura(hora));
      await tester.pump(Duration.zero);
      posicao.encerrar();
      expect(posicao.caminhada, isNull);
      aderir();
      expect(posicao.idParaSos('5f1c'), isNot(antigo));
      espera.complete(_resultado(pedidos.first));
      await tester.pump(Duration.zero);
      expect(posicao.situacao, contains('nova posição'));
      expect(pedidos.last.url.path, '/v1/walks/$antigo/end');
    },
  );

  testar('retry verifica de novo a permissão mesmo sem evento de pausa', (
    tester,
  ) async {
    aderir();
    responder = (_) async => throw http.ClientException('offline');
    posicao.receber(leitura(hora));
    await tester.pump(Duration.zero);
    permissao = 0;
    hora = hora.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(posicao.compartilhando, isFalse);
    expect(pedidos, hasLength(2));
    expect(pedidos.last.url.path, endsWith('/end'));
  });

  testar(
    'respeita Retry-After inclusive ao reconectar; não confirma UUID estranho',
    (tester) async {
      aderir();
      responder = (_) async => http.Response(
        '{"error":"overloaded","message":"Tente mais tarde."}',
        503,
        headers: {'retry-after': '60'},
      );
      posicao.receber(leitura(hora));
      await tester.pump(Duration.zero);
      posicao.reconectar();
      hora = hora.add(const Duration(seconds: 59));
      await tester.pump(const Duration(seconds: 59));
      expect(pedidos, hasLength(1));
      responder = (_) async => json(200, {
        'results': [
          {'id': 'outro', 'status': 'accepted'},
        ],
      });
      hora = hora.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(pedidos, hasLength(2));
      expect(posicao.situacao, contains('aguardando envio'));
      responder = (pedido) async => _resultado(pedido);
      hora = hora.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(posicao.situacao, contains('recebida'));
      expect(pedidos.map((p) => p.body).toSet(), hasLength(1));
    },
  );

  for (final inicial in [true, false]) {
    for (final revogar in [true, false]) {
      testar(
        '${revogar ? "permissão revogada" : "GPS desligado"} sem pausa durante refresh ${inicial ? "preventivo" : "após 401"} impede o envio',
        (tester) async {
          if (inicial) {
            await sessao.renovar(
              par(1, acessoVale: const Duration(minutes: 1)),
            );
          }
          final espera = Completer<http.Response>();
          responder = (pedido) async => switch (pedido.url.path) {
            '/v1/sessions/refresh' => espera.future,
            '/v1/outbox' => naoAutorizado(),
            _ => http.Response('', 204),
          };
          aderir();
          posicao.receber(leitura(hora));
          await tester.pump(Duration.zero);
          expect(pedidos.last.url.path, '/v1/sessions/refresh');
          if (revogar) {
            permissao = 0;
          } else {
            gpsLigado = false;
          }
          espera.complete(renovou(2));
          await tester.pump(const Duration(seconds: 10));
          expect(posicao.compartilhando, isFalse);
          expect(pedidos.map((p) => p.url.path), [
            if (!inicial) '/v1/outbox',
            '/v1/sessions/refresh',
            endsWith('/end'),
          ]);
          expect(_corpo(pedidos.last), isEmpty);
          expect(sessao.aberta, isTrue);
        },
      );
    }
  }

  testar(
    'guarda síncrona impede envio após parar durante a verificação do GPS',
    (tester) async {
      final espera = Completer<int>();
      var consultou = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/geolocator'),
        (chamada) async {
          if (chamada.method != 'checkPermission') return true;
          consultou = true;
          return espera.future;
        },
      );
      aderir();
      posicao.receber(leitura(hora));
      await tester.pump(Duration.zero);
      expect(consultou, isTrue);
      posicao.parar();
      espera.complete(2);
      await tester.pump(const Duration(seconds: 5));
      expect(pedidos.single.url.path, endsWith('/end'));
      expect(_corpo(pedidos.single), isEmpty);
    },
  );

  for (final motivo in ['sair', 'outra conta', 'parar', 'pausar']) {
    testar('durante refresh: $motivo impede repetir a posição', (tester) async {
      final espera = Completer<http.Response>();
      responder = (pedido) async => switch (pedido.url.path) {
        '/v1/sessions/refresh' => espera.future,
        '/v1/outbox' => naoAutorizado(),
        _ => http.Response('', 204),
      };
      aderir();
      posicao.receber(leitura(hora));
      await tester.pump(Duration.zero);
      expect(pedidos.last.url.path, '/v1/sessions/refresh');
      switch (motivo) {
        case 'sair':
          await sessao.sair();
        case 'outra conta':
          await sessao.abrir(par(3, conta: 'nova'));
        case 'parar':
          posicao.parar();
        case 'pausar':
          posicao.foco(false);
      }
      espera.complete(renovou(2));
      await tester.pump(const Duration(seconds: 10));
      expect(pedidos.where((p) => p.url.path == '/v1/outbox'), hasLength(1));
      expect(posicao.idParaSos('5f1c'), isNull);
      if (motivo == 'outra conta') {
        expect(sessao.credenciais?.contaId, 'nova');
      }
    });
  }

  testar('duplicata confirma entrega, recusa desliga e não acumula histórico', (
    tester,
  ) async {
    aderir();
    responder = (pedido) async => _resultado(pedido, 'duplicate');
    posicao.receber(leitura(hora));
    await tester.pump(Duration.zero);
    expect(posicao.situacao, contains('recebida'));
    hora = agora.add(const Duration(minutes: 5));
    responder = (pedido) async => pedido.url.path.endsWith('/end')
        ? http.Response('', 204)
        : _resultado(pedido, 'rejected');
    posicao.receber(leitura(hora));
    await tester.pump(Duration.zero);
    expect(posicao.compartilhando, isFalse);
    posicao.reconectar();
    await tester.pump(const Duration(minutes: 20));
    expect(pedidos, hasLength(3));
  });

  testar(
    'SOS não depende da posição nem vincula adesão futura; SMS permanece independente',
    (tester) async {
      final cofre = CofreNaMemoria();
      AlertaSos criar() => AlertaSos(
        sessao,
        cliente,
        idDaCaminhada: posicao.idParaSos,
        agora: () => hora,
        cofre: cofre,
      );
      final sos = criar()..receber(leitura(hora));
      responder = (_) async => throw http.ClientException('offline');
      await sos.pedir();
      final original = pedidos.single;
      expect(_corpo(original), isNot(contains('walk_id')));
      aderir();
      final id = posicao.idParaSos('5f1c')!;
      await sos.tentar();
      expect(pedidos.last.body, original.body);
      sos.limpar();
      await sos.pedir();
      final vinculado = pedidos.last;
      expect(_corpo(vinculado)['walk_id'], id);
      expect(_corpo(vinculado)['position'], _corpo(original)['position']);
      expect(sos.mensagem, isNot(contains(id)));
      expect(cofre.valores.values.single, isNot(contains(id)));
      await sos.tentar();
      expect(pedidos.last.body, vinculado.body);
      posicao.parar();
      await sos.tentar();
      final semVinculo = _corpo(vinculado)..remove('walk_id');
      expect(_corpo(pedidos.last), semVinculo);
      aderir();
      await sos.tentar();
      expect(_corpo(pedidos.last), semVinculo);
      sos.dispose();
      // Resposta de API antiga: ignora o campo extra, confirma o SOS normal.
      responder = (pedido) async => json(201, {
        'id': _corpo(pedido)['id'],
        'received_at': hora.toIso8601String(),
        'status': 'open',
        'contact_status': 'simulated',
      });
      final restaurado = criar();
      await restaurado.restaurar();
      expect(_corpo(pedidos.last), semVinculo);
      expect(restaurado.registrado, isTrue);
      restaurado.dispose();
    },
  );

  testar('falha no vínculo opcional não atrasa nem bloqueia o SOS', (
    tester,
  ) async {
    final sos = AlertaSos(
      sessao,
      cliente,
      agora: () => hora,
      cofre: CofreNaMemoria(),
      idDaCaminhada: (_) => throw StateError('indisponível'),
    );
    responder = (pedido) async => json(201, {
      'id': _corpo(pedido)['id'],
      'received_at': hora.toIso8601String(),
      'status': 'open',
      'contact_status': 'simulated',
    });
    await sos.pedir();
    expect(sos.registrado, isTrue);
    expect(_corpo(pedidos.single), isNot(contains('walk_id')));
    sos.dispose();
  });

  testar(
    'Caminho real: explica, permite recusar, usa o GPS do mapa e para sem rede',
    (tester) async {
      final app = Caminhada(sessao, cliente)..progresso = Progresso(rota);
      final messenger = tester.binding.defaultBinaryMessenger;
      const eventos = 'flutter.baseflow.com/geolocator_updates';
      messenger.setMockMethodCallHandler(
        const MethodChannel(eventos),
        (_) async => null,
      );
      Future<void> tocar(String nome) async {
        final botao = find.text(nome);
        await tester.ensureVisible(botao);
        await tester.pumpAndSettle();
        await tester.tap(botao);
        await tester.pumpAndSettle();
      }

      Future<void> gps() async {
        final dados = leitura(DateTime.now()).toJson();
        await messenger.handlePlatformMessage(
          eventos,
          const StandardMethodCodec().encodeSuccessEnvelope(dados),
          null,
        );
        await tester.pump(Duration.zero);
      }

      app.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpWidget(
        MaterialApp(theme: TemaRota.sol, home: TelaOffline(app, Rotas.caminho)),
      );
      await tester.pumpAndSettle();
      await tocar('Iniciar caminhada');
      const aviso = 'Compartilhar minha posição nesta caminhada';
      await tocar(aviso);
      expect(
        find.textContaining('Não há monitoramento ao vivo'),
        findsOneWidget,
      );
      await tocar(aviso);
      await gps();
      expect(pedidos, isEmpty);
      await tocar(aviso);
      await tocar('Concordo em compartilhar');
      await gps();
      expect(pedidos.single.url.path, '/v1/outbox');
      expect(app.sos.posicao, isNotNull);
      responder = (_) async => throw http.ClientException('offline');
      await tocar('Parar de compartilhar');
      await gps();
      expect(pedidos.last.url.path, endsWith('/end'));
      await tocar('Cheguei ou quero encerrar a caminhada');
      expect(find.text('Iniciar caminhada'), findsOneWidget);
      app.dispose();
      await tester.pump();
    },
  );
}
