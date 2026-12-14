import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/falha_da_api.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/credenciais.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/telas/abas/tela_caminho.dart';
import 'package:rota_da_luz/telas/entrada/tela_entrar.dart';
import 'package:rota_da_luz/telas/sos/tela_sos.dart';

import 'app_de_teste.dart';

/// Relógio fixo dos testes.
final agora = DateTime.utc(2027, 3, 10, 9);

Credenciais par(
  int n, {
  String conta = '5f1c',
  Duration acessoVale = const Duration(hours: 1),
}) => Credenciais(
  tokenDeAcesso: 'rdl_at_$n',
  acessoVenceEm: agora.add(acessoVale),
  tokenDeRenovacao: 'rdl_rt_$n',
  renovacaoVenceEm: agora.add(const Duration(days: 90)),
  contaId: conta,
  cadastroCompleto: true,
);

http.Response json(int status, Map<String, Object?> corpo) => http.Response(
  jsonEncode(corpo),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Resposta da renovação com o par [n].
http.Response renovou(int n) => json(200, {
  'access_token': 'rdl_at_$n',
  'access_expires_at': agora.add(const Duration(hours: 1)).toIso8601String(),
  'refresh_token': 'rdl_rt_$n',
  'refresh_expires_at': agora.add(const Duration(days: 90)).toIso8601String(),
  'account': {'id': '5f1c', 'profile_complete': true},
});

http.Response naoAutorizado() => json(401, {
  'error': 'unauthorized',
  'message': 'Entre de novo para continuar.',
});

http.Response sessaoTerminou(String codigo) => json(401, {
  'error': codigo,
  'message': 'Sua sessão terminou. Entre de novo com o código.',
});

/// Uma API de mentira que anota os pedidos.
class ApiFalsa {
  ApiFalsa(this.responder);

  /// Responde a cada pedido. `token` é o do cabeçalho Authorization.
  final Future<http.Response> Function(http.Request pedido, String? token)
  responder;

  final pedidos = <String>[];

  ClienteApi cliente() {
    final cliente = ClienteApi(
      endereco: Uri.parse('http://teste.local'),
      clienteHttp: MockClient((pedido) async {
        final token = pedido.headers['authorization']?.replaceFirst(
          'Bearer ',
          '',
        );
        pedidos.add(
          '${pedido.method} ${pedido.url.path}'
          '${token == null ? '' : ' $token'}'
          '${pedido.url.path == '/v1/sessions/refresh' ? ' ${(jsonDecode(pedido.body) as Map<String, Object?>)['refresh_token']}' : ''}',
        );
        return responder(pedido, token);
      }),
    );
    addTearDown(cliente.fechar);
    return cliente;
  }
}

void main() {
  late CofreNaMemoria cofre;
  late Sessao sessao;

  Future<void> abrirSessao(Credenciais credenciais) async {
    cofre = CofreNaMemoria();
    sessao = Sessao(cofre: cofre);
    addTearDown(sessao.dispose);
    await sessao.abrir(credenciais);
  }

  ClienteDaSessao clienteCom(ApiFalsa api) =>
      ClienteDaSessao(api: api.cliente(), sessao: sessao, agora: () => agora);

  Credenciais? guardadas() {
    final texto = cofre.valores[Sessao.chaveNoCofre];
    return texto == null ? null : Credenciais.lerGuardadas(texto);
  }

  group('ClienteDaSessao', () {
    test('manda o token de acesso no pedido', () async {
      await abrirSessao(par(1));
      final api = ApiFalsa((_, _) async => json(200, {'ok': true}));

      final resposta = await clienteCom(api).get('/v1/me');

      expect(resposta, {'ok': true});
      expect(api.pedidos, ['GET /v1/me rdl_at_1']);
    });

    test('o POST leva o corpo e o token de acesso', () async {
      await abrirSessao(par(1));
      Object? corpo;
      final api = ApiFalsa((pedido, _) async {
        corpo = jsonDecode(pedido.body);
        return json(200, {'results': <Object?>[]});
      });

      final resposta = await clienteCom(api)
          .post('/v1/outbox', corpo: {'items': <Object?>[]});

      expect(resposta, {'results': <Object?>[]});
      expect(corpo, {'items': <Object?>[]});
      expect(api.pedidos, ['POST /v1/outbox rdl_at_1']);
    });

    test('sem sessão não faz pedido', () async {
      cofre = CofreNaMemoria();
      sessao = Sessao(cofre: cofre);
      addTearDown(sessao.dispose);
      final api = ApiFalsa((_, _) async => json(200, {}));

      await expectLater(
        clienteCom(api).get('/v1/me'),
        throwsA(isA<ErroDaApi>().having((e) => e.status, 'status', 401)),
      );
      expect(api.pedidos, isEmpty);
    });

    test('faltando menos de 5 min, renova antes e grava o par novo antes de '
        'usar', () async {
      await abrirSessao(par(1, acessoVale: const Duration(minutes: 4)));
      Credenciais? noCofreNoPedido;
      final api = ApiFalsa((pedido, token) async {
        if (pedido.url.path == '/v1/sessions/refresh') return renovou(2);
        noCofreNoPedido = guardadas();
        return json(200, {});
      });

      await clienteCom(api).get('/v1/me');

      expect(api.pedidos, [
        'POST /v1/sessions/refresh rdl_rt_1',
        'GET /v1/me rdl_at_2',
      ]);
      expect(noCofreNoPedido?.tokenDeAcesso, 'rdl_at_2');
      expect(sessao.credenciais?.tokenDeRenovacao, 'rdl_rt_2');
    });

    test('com mais de 5 min, não renova', () async {
      await abrirSessao(par(1, acessoVale: const Duration(minutes: 6)));
      final api = ApiFalsa((_, _) async => json(200, {}));

      await clienteCom(api).get('/v1/me');

      expect(api.pedidos, ['GET /v1/me rdl_at_1']);
    });

    test('401 num pedido renova uma vez e repete', () async {
      await abrirSessao(par(1));
      final api = ApiFalsa((pedido, token) async {
        if (pedido.url.path == '/v1/sessions/refresh') return renovou(2);
        return token == 'rdl_at_2' ? json(200, {'ok': true}) : naoAutorizado();
      });

      final resposta = await clienteCom(api).put('/v1/me/profile', corpo: {});

      expect(resposta, {'ok': true});
      expect(api.pedidos, [
        'PUT /v1/me/profile rdl_at_1',
        'POST /v1/sessions/refresh rdl_rt_1',
        'PUT /v1/me/profile rdl_at_2',
      ]);
    });

    test('outro 401 depois de renovar volta para quem pediu', () async {
      await abrirSessao(par(1));
      final api = ApiFalsa((pedido, _) async {
        if (pedido.url.path == '/v1/sessions/refresh') return renovou(2);
        return naoAutorizado();
      });

      await expectLater(
        clienteCom(api).get('/v1/me'),
        throwsA(
          isA<ErroDaApi>().having((e) => e.codigo, 'codigo', 'unauthorized'),
        ),
      );
      expect(api.pedidos, hasLength(3));
      // Um 401 num pedido comum não tira ninguém da conta.
      expect(sessao.aberta, isTrue);
    });

    test('vários 401 ao mesmo tempo fazem uma renovação só', () async {
      await abrirSessao(par(1));
      final renovacao = Completer<http.Response>();
      final api = ApiFalsa((pedido, token) {
        if (pedido.url.path == '/v1/sessions/refresh') {
          return renovacao.future;
        }
        return Future.value(
          token == 'rdl_at_2' ? json(200, {}) : naoAutorizado(),
        );
      });
      final cliente = clienteCom(api);

      final pedidos = Future.wait([
        cliente.get('/v1/me'),
        cliente.get('/v1/me'),
        cliente.get('/v1/me'),
      ]);
      await pumpEventQueue();
      renovacao.complete(renovou(2));
      await pedidos;

      expect(
        api.pedidos.where((p) => p.startsWith('POST /v1/sessions/refresh')),
        hasLength(1),
      );
      expect(
        api.pedidos.where((p) => p == 'GET /v1/me rdl_at_2'),
        hasLength(3),
      );
    });

    test('401 com o token velho usa o par que outro pedido trouxe', () async {
      await abrirSessao(par(1));
      final respostaVelha = Completer<http.Response>();
      final api = ApiFalsa((pedido, token) {
        if (pedido.url.path == '/v1/sessions/refresh') {
          return Future.value(renovou(9));
        }
        if (token == 'rdl_at_1') return respostaVelha.future;
        return Future.value(json(200, {}));
      });

      final pedido = clienteCom(api).get('/v1/me');
      await pumpEventQueue();
      // Enquanto o pedido esperava, outro pedido renovou a sessão.
      await sessao.renovar(par(2));
      respostaVelha.complete(naoAutorizado());
      await pedido;

      expect(api.pedidos, ['GET /v1/me rdl_at_1', 'GET /v1/me rdl_at_2']);
    });

    for (final resultado in [
      naoAutorizado(),
      json(200, {'ok': true}),
    ]) {
      test(
        'ignora resposta ${resultado.statusCode} de outra entrada',
        () async {
          await abrirSessao(par(1));
          final resposta = Completer<http.Response>();
          final api = ApiFalsa((_, _) => resposta.future);
          final pedido = clienteCom(api).get('/v1/me');
          await pumpEventQueue();
          await sessao.abrir(par(2, conta: 'b'));
          resposta.complete(resultado);
          await expectLater(pedido, throwsA(ClienteDaSessao.semSessao));
          expect(api.pedidos, hasLength(1));
          expect(guardadas()?.contaId, 'b');
        },
      );
    }

    for (final resultado in [renovou(2), sessaoTerminou('session_revoked')]) {
      test('isola renovação ${resultado.statusCode} após reentrada', () async {
        const vencido = Duration.zero;
        await abrirSessao(par(1, acessoVale: vencido));
        final resposta = Completer<http.Response>();
        final api = ApiFalsa((pedido, token) {
          if (pedido.url.path != '/v1/sessions/refresh') {
            return Future.value(json(200, {}));
          }
          return pedido.body.contains('rdl_rt_1')
              ? resposta.future
              : Future.value(renovou(4));
        });
        final cliente = clienteCom(api);
        final anterior = cliente.get('/v1/me');
        await pumpEventQueue();
        await sessao.sair();
        await sessao.abrir(par(3, acessoVale: vencido));
        await cliente.get('/v1/me');
        resposta.complete(resultado);
        await expectLater(anterior, throwsA(isA<ErroDaApi>()));
        expect(guardadas()?.tokenDeAcesso, 'rdl_at_4');
        expect(sessao.credenciais?.tokenDeAcesso, 'rdl_at_4');
        expect(api.pedidos, [
          'POST /v1/sessions/refresh rdl_rt_1',
          'POST /v1/sessions/refresh rdl_rt_3',
          'GET /v1/me rdl_at_4',
        ]);
      });
    }

    test('renovação tardia não reabre a sessão', () async {
      await abrirSessao(par(1, acessoVale: Duration.zero));
      final resposta = Completer<http.Response>();
      final api = ApiFalsa((_, _) => resposta.future);
      final pedido = clienteCom(api).get('/v1/me');
      await pumpEventQueue();
      await sessao.sair();
      resposta.complete(renovou(2));
      await expectLater(pedido, throwsA(ClienteDaSessao.semSessao));
      expect(cofre.valores, isEmpty);
      expect(sessao.aberta, isFalse);
    });

    test('recusa renovação de conta divergente', () async {
      await abrirSessao(par(1, conta: 'outra', acessoVale: Duration.zero));
      final api = ApiFalsa((_, _) async => renovou(2));
      await expectLater(
        clienteCom(api).get('/v1/me'),
        throwsA(isA<SemResposta>()),
      );
      expect(api.pedidos, hasLength(1));
      expect(guardadas()?.contaId, 'outra');
    });

    test('revalida autorização de envio depois de renovar', () async {
      await abrirSessao(par(1));
      var autorizado = true;
      final api = ApiFalsa((pedido, token) async {
        if (pedido.url.path == '/v1/sessions/refresh') {
          autorizado = false;
          return renovou(2);
        }
        return naoAutorizado();
      });
      await expectLater(
        clienteCom(api)
            .post('/v1/outbox', corpo: {}, autorizado: () => autorizado),
        throwsA(ClienteDaSessao.semSessao),
      );
      expect(api.pedidos, [
        'POST /v1/outbox rdl_at_1',
        'POST /v1/sessions/refresh rdl_rt_1',
      ]);
      expect(sessao.aberta, isTrue);
    });

    for (final (nome, falha) in [
      ('sem internet', () async => throw http.ClientException('sem rede')),
      (
        'com 5xx',
        () async => json(503, {'error': 'internal_error', 'message': 'Erro.'}),
      ),
    ]) {
      test('renovação $nome continua logado e tenta de novo depois', () async {
        await abrirSessao(par(1, acessoVale: const Duration(minutes: -10)));
        final api = ApiFalsa((pedido, token) {
          if (pedido.url.path == '/v1/sessions/refresh') return falha();
          return Future.value(json(200, {}));
        });
        final cliente = clienteCom(api);

        await expectLater(
          cliente.get('/v1/me'),
          throwsA(
            isA<FalhaDaApi>().having((f) => f.passageira, 'passageira', isTrue),
          ),
        );
        expect(sessao.aberta, isTrue);
        expect(sessao.terminouPelaApi, isFalse);
        expect(guardadas()?.tokenDeRenovacao, 'rdl_rt_1');
        // O token de acesso vencido não foi usado.
        expect(api.pedidos, ['POST /v1/sessions/refresh rdl_rt_1']);
      });
    }

    test('sem internet perto de vencer, usa o token que ainda vale', () async {
      await abrirSessao(par(1, acessoVale: const Duration(minutes: 3)));
      final api = ApiFalsa((pedido, _) async {
        if (pedido.url.path == '/v1/sessions/refresh') {
          throw http.ClientException('sem rede');
        }
        return json(200, {'ok': true});
      });

      expect(await clienteCom(api).get('/v1/me'), {'ok': true});
      expect(api.pedidos.last, 'GET /v1/me rdl_at_1');
    });

    for (final codigo in [
      'session_expired',
      'session_revoked',
      'invalid_refresh_token',
    ]) {
      test('$codigo na renovação apaga os tokens e termina a sessão', () async {
        await abrirSessao(par(1));
        final api = ApiFalsa((pedido, _) async {
          if (pedido.url.path == '/v1/sessions/refresh') {
            return sessaoTerminou(codigo);
          }
          return naoAutorizado();
        });

        await expectLater(
          clienteCom(api).get('/v1/me'),
          throwsA(isA<ErroDaApi>().having((e) => e.codigo, 'codigo', codigo)),
        );
        expect(sessao.aberta, isFalse);
        expect(sessao.terminouPelaApi, isTrue);
        expect(cofre.valores, isEmpty);
      });
    }
  });

  group('No app', () {
    Future<ClienteDaSessao> abrirApp(
      WidgetTester tester,
      ApiFalsa api, {
      String local = Rotas.caminho,
    }) async {
      await abrirSessao(par(1));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cliente = api.cliente();
      await tester.pumpWidget(
        AppDeTeste(localInicial: local, api: cliente, sessao: sessao),
      );
      await tester.pumpAndSettle();
      return ClienteDaSessao(api: cliente, sessao: sessao, agora: () => agora);
    }

    testWidgets('sem rede, continua logado no Caminho', (tester) async {
      final api = ApiFalsa((_, _) async => throw http.ClientException('x'));
      final cliente = await abrirApp(tester, api);
      await sessao.renovar(par(1, acessoVale: Duration.zero));

      await expectLater(cliente.get('/v1/me'), throwsA(isA<SemResposta>()));
      await tester.pumpAndSettle();

      expect(find.byType(TelaCaminho), findsOneWidget);
      expect(sessao.aberta, isTrue);
    });

    testWidgets('401 na renovação volta para Entrar com o aviso', (
      tester,
    ) async {
      final api = ApiFalsa((pedido, _) async {
        if (pedido.url.path == '/v1/sessions/refresh') {
          return sessaoTerminou('session_revoked');
        }
        return naoAutorizado();
      });
      final cliente = await abrirApp(tester, api);

      await expectLater(cliente.get('/v1/me'), throwsA(isA<ErroDaApi>()));
      await tester.pumpAndSettle();

      expect(find.byType(TelaEntrar), findsOneWidget);
      expect(find.text(avisoDeSessaoTerminada), findsOneWidget);

      // O aviso some quando a pessoa começa a digitar.
      await tester.enterText(find.byKey(const ValueKey('campo-celular')), '1');
      await tester.pump();
      expect(find.text(avisoDeSessaoTerminada), findsNothing);
    });

    testWidgets('com a sessão terminada, o SOS continua na tela', (
      tester,
    ) async {
      final api = ApiFalsa((pedido, _) async {
        if (pedido.url.path == '/v1/sessions/refresh') {
          return sessaoTerminou('session_expired');
        }
        return naoAutorizado();
      });
      final cliente = await abrirApp(tester, api, local: Rotas.sos);

      await expectLater(cliente.get('/v1/me'), throwsA(isA<ErroDaApi>()));
      await tester.pumpAndSettle();

      expect(find.byType(TelaSos), findsOneWidget);
    });
  });
}
