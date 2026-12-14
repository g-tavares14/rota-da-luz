import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/fila/banco_da_fila.dart';
import 'package:rota_da_luz/fila/fila_de_saida.dart';
import 'package:rota_da_luz/fila/item_da_fila.dart';
import 'package:rota_da_luz/fila/politica_de_repeticao.dart';
import 'package:rota_da_luz/fila/uuid_v7.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/credenciais.dart';
import 'package:rota_da_luz/sessao/sessao.dart';

final inicio = DateTime.utc(2027, 3, 10, 9);

Credenciais credenciais({String conta = 'conta-a'}) => Credenciais(
  tokenDeAcesso: conta == 'conta-a' ? 'rdl_at_1' : 'rdl_at_2',
  acessoVenceEm: inicio.add(const Duration(hours: 1)),
  tokenDeRenovacao: 'rdl_rt_1',
  renovacaoVenceEm: inicio.add(const Duration(days: 90)),
  contaId: conta,
  cadastroCompleto: true,
);

http.Response json(
  int status,
  Map<String, Object?> corpo, {
  Map<String, String> cabecalhos = const {},
}) => http.Response(
  jsonEncode(corpo),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...cabecalhos},
);

/// O `results` de uma API que aceita tudo.
http.Response aceitaTudo(http.Request pedido) {
  final itens = (jsonDecode(pedido.body) as Map<String, Object?>)['items']!;
  return json(200, {
    'results': [
      for (final item in itens as List<Object?>)
        {'id': (item! as Map<String, Object?>)['id'], 'status': 'accepted'},
    ],
  });
}

/// Ids e tipos de cada lote que chegou à API falsa.
List<Map<String, Object?>> itensDo(http.Request pedido) => [
  for (final item
      in (jsonDecode(pedido.body) as Map<String, Object?>)['items']!
          as List<Object?>)
    item! as Map<String, Object?>,
];

void main() {
  group('FilaDeSaida', () {
    late BancoDaFila banco;
    late Sessao sessao;
    late DateTime agora;
    late List<http.Request> pedidos;
    late FutureOr<http.Response> Function(http.Request pedido) responder;
    late List<Duration> esperas;

    setUp(() async {
      banco = BancoDaFila.naMemoria();
      addTearDown(banco.fechar);
      sessao = Sessao(cofre: CofreNaMemoria());
      addTearDown(sessao.dispose);
      await sessao.abrir(credenciais());
      agora = inicio;
      pedidos = [];
      responder = aceitaTudo;
      esperas = [];
    });

    FilaDeSaida criarFila() {
      final api = ClienteApi(
        endereco: Uri.parse('http://teste.local'),
        clienteHttp: MockClient((pedido) async {
          pedidos.add(pedido);
          return responder(pedido);
        }),
      );
      addTearDown(api.fechar);
      return FilaDeSaida(
        banco: banco,
        cliente: ClienteDaSessao(api: api, sessao: sessao, agora: () => agora),
        sessao: sessao,
        politica: PoliticaDeRepeticao(Random(3)),
        agora: () => agora,
        esperar: (espera) async => esperas.add(espera),
      );
    }

    const dados = {'point': 'destino', 'method': 'gps', 'provisional': true};
    test(
      'passaporte sincroniza uma vez e separa conta e rota provisória',
      () async {
        expect(banco.carimbar('conta-a', dados, agora), isTrue);
        expect(banco.carimbar('conta-a', dados, agora), isFalse);
        expect(banco.passaporte('conta-b'), isEmpty);
        expect(
          banco.passaporte('conta-a')[('destino', true)]?.estado,
          'pending',
        );
        await criarFila().aoVoltarOSinal();
        expect(itensDo(pedidos.single).single['data'], dados);
        expect(banco.passaporte('conta-a')[('destino', true)]?.estado, 'sent');
        expect(banco.carimbar('conta-a', dados, agora), isFalse);
        expect(banco.carimbar('conta-b', dados, agora), isTrue);
        expect(
          banco.carimbar('conta-a', {...dados, 'provisional': false}, agora),
          isTrue,
        );
        expect(banco.contar(), 2);
      },
    );
    test('carimbo continua pendente para a conta que o registrou', () async {
      banco.carimbar('conta-a', dados, agora);
      final resposta = Completer<http.Response>();
      responder = (_) => resposta.future;
      final fila = criarFila();
      final envio = fila.enviar();
      await pumpEventQueue();
      await sessao.abrir(credenciais(conta: 'conta-b'));
      resposta.complete(
        json(401, {'error': 'unauthorized', 'message': 'Sessão encerrada.'}),
      );
      await envio;
      expect(pedidos, hasLength(1));
      expect(banco.passaporte('conta-a').values.single.estado, 'pending');
      expect(banco.passaporte('conta-b'), isEmpty);
      responder = aceitaTudo;
      await sessao.abrir(credenciais());
      await fila.enviar();
      expect(banco.passaporte('conta-a').values.single.estado, 'sent');
    });

    test('recusa e expiração permitem uma nova captura', () {
      banco.carimbar('conta-a', dados, agora);
      final item = banco
          .prontos(contaId: 'conta-a', agora: agora, limite: 1)
          .single;
      banco.recusar(item.id, 'invalid');
      expect(banco.passaporte('conta-a').values.single.motivo, 'invalid');
      expect(banco.passaporte('conta-a').values.single.estado, 'rejected');
      expect(banco.carimbar('conta-a', dados, agora), isTrue);
      banco.apagarAntigos(agora.add(const Duration(days: 31)));
      expect(banco.passaporte('conta-a').values.single.estado, 'expired');
      expect(banco.carimbar('conta-a', dados, agora), isTrue);
    });

    /// Guarda [n] itens sem mandar, como se o celular estivesse sem sinal.
    void guardarSemSinal(int n, TipoDeItem tipo) {
      for (var i = 0; i < n; i++) {
        banco.guardar(
          ItemDaFila(
            id: uuidV7(agora: agora),
            contaId: 'conta-a',
            tipo: tipo,
            dados: {'i': i},
            registradoEm: agora.add(Duration(seconds: i)),
          ),
        );
      }
    }

    test(
      'reconexão envia os três registros na ordem definida pela fila',
      () async {
        guardarSemSinal(2, TipoDeItem.posicao);
        guardarSemSinal(1, TipoDeItem.carimbo);
        await criarFila().aoVoltarOSinal();
        final itens = itensDo(pedidos.single);
        expect(itens.map((i) => i['type']), ['stamp', 'position', 'position']);
        expect(itens.map((i) => (i['data']! as Json)['i']), [0, 1, 0]);
        expect(banco.contar(), 0);
      },
    );

    test('item novo sai na hora e some da fila quando chega', () async {
      final fila = criarFila();

      final id = fila.adicionar(TipoDeItem.carimbo, {'city': 'guararema'});
      await fila.enviar();

      expect(pedidos.single.url.path, '/v1/outbox');
      expect(pedidos.single.headers['authorization'], 'Bearer rdl_at_1');
      expect(itensDo(pedidos.single).single, {
        'id': id,
        'type': 'stamp',
        'recorded_at': '2027-03-10T09:00:00.000Z',
        'data': {'city': 'guararema'},
      });
      expect(banco.contar(), 0);
    });

    test('sem ninguém dentro, não guarda nem manda', () async {
      await sessao.sair();
      final fila = criarFila();

      expect(fila.adicionar(TipoDeItem.carimbo, {}), isNull);
      await fila.enviar();

      expect(pedidos, isEmpty);
      expect(banco.contar(), 0);
    });

    test('duplicate sai da fila e rejected fica guardado', () async {
      guardarSemSinal(3, TipoDeItem.posicao);
      final ids = [
        for (final i in banco.prontos(
          contaId: 'conta-a',
          agora: agora,
          limite: 3,
        ))
          i.id,
      ];
      responder = (_) => json(200, {
        'results': [
          {'id': ids[0], 'status': 'accepted'},
          {'id': ids[1], 'status': 'duplicate'},
          {'id': ids[2], 'status': 'rejected', 'error': 'invalid_recorded_at'},
        ],
      });

      await criarFila().enviar();

      expect(banco.contar(), 0);
      expect(banco.contar(estado: 'rejected'), 1);
      expect(banco.erroDe(ids[2]), 'invalid_recorded_at');
    });

    test('250 itens saem em dois lotes, carimbos primeiro', () async {
      guardarSemSinal(240, TipoDeItem.posicao);
      guardarSemSinal(10, TipoDeItem.carimbo);

      await criarFila().enviar();

      expect(pedidos.map((p) => itensDo(p).length), [200, 50]);
      expect(
        itensDo(pedidos.first).take(10).map((i) => i['type']),
        everyElement('stamp'),
      );
      expect(banco.contar(), 0);
    });

    test('503 com Retry-After deixa para depois do tempo da API', () async {
      guardarSemSinal(2, TipoDeItem.carimbo);
      responder = (_) => json(
        503,
        {'error': 'overloaded', 'message': 'Tente de novo em instantes.'},
        cabecalhos: {'retry-after': '30'},
      );
      final fila = criarFila();

      await fila.enviar();

      expect(pedidos, hasLength(1));
      expect(banco.contar(), 2);
      expect(
        banco.prontos(contaId: 'conta-a', agora: agora, limite: 10),
        isEmpty,
      );
      final depois = banco.prontos(
        contaId: 'conta-a',
        agora: agora.add(const Duration(seconds: 33)),
        limite: 10,
      );
      expect(depois.map((i) => i.tentativas), [1, 1]);
    });

    test('sem rede, nada se perde e a espera cresce', () async {
      guardarSemSinal(1, TipoDeItem.carimbo);
      responder = (_) => throw http.ClientException('sem rede');
      final fila = criarFila();

      for (var tentativa = 1; tentativa <= 4; tentativa++) {
        await fila.enviar();
        agora = agora.add(const Duration(minutes: 15));
      }

      expect(pedidos, hasLength(4));
      expect(banco.contar(), 1);
      expect(
        banco
            .prontos(contaId: 'conta-a', agora: agora, limite: 1)
            .single
            .tentativas,
        4,
      );
    });

    test('três falhas seguidas tiram as posições por 5 min', () async {
      guardarSemSinal(1, TipoDeItem.posicao);
      guardarSemSinal(1, TipoDeItem.carimbo);
      responder = (_) => throw http.ClientException('sem rede');
      final fila = criarFila();
      for (var i = 0; i < 3; i++) {
        if (i > 0) agora = agora.add(const Duration(minutes: 15));
        await fila.enviar();
      }
      agora = agora.add(const Duration(minutes: 1));

      responder = aceitaTudo;
      pedidos.clear();
      await fila.enviar();

      // Só o carimbo foi; a posição volta depois do primeiro lote que chega.
      expect(itensDo(pedidos.first).map((i) => i['type']), ['stamp']);
      expect(itensDo(pedidos.last).map((i) => i['type']), ['position']);
      expect(banco.contar(), 0);
    });

    test('413 manda de novo com a metade', () async {
      guardarSemSinal(8, TipoDeItem.posicao);
      responder = (pedido) => itensDo(pedido).length > 2
          ? json(413, {
              'error': 'payload_too_large',
              'message': 'Grande demais.',
            })
          : aceitaTudo(pedido);

      await criarFila().enviar();

      expect(pedidos.map((p) => itensDo(p).length), [8, 4, 2, 2, 2, 2]);
      expect(banco.contar(), 0);
    });

    test('a sessão que termina na API para o envio sem apagar nada', () async {
      guardarSemSinal(2, TipoDeItem.carimbo);
      agora = inicio.add(const Duration(hours: 2)); // token de acesso vencido
      responder = (_) => json(401, {
        'error': 'session_expired',
        'message': 'Sua sessão terminou.',
      });

      await criarFila().enviar();

      expect(pedidos.map((p) => p.url.path), ['/v1/sessions/refresh']);
      expect(sessao.aberta, isFalse);
      expect(banco.contar(), 2);
    });

    test('itens de outra conta esperam o login dela', () async {
      guardarSemSinal(1, TipoDeItem.carimbo);
      await sessao.abrir(credenciais(conta: 'conta-b'));

      await criarFila().enviar();

      expect(pedidos, isEmpty);
      expect(banco.contar(), 1);
    });

    test('item sem resultado fica para o próximo envio', () async {
      guardarSemSinal(1, TipoDeItem.carimbo);
      responder = (_) => json(200, {'results': <Object?>[]});

      await criarFila().enviar();

      expect(pedidos, hasLength(1));
      expect(banco.contar(), 1);
    });

    test('dois envios ao mesmo tempo fazem um só', () async {
      guardarSemSinal(1, TipoDeItem.carimbo);
      final fila = criarFila();

      await Future.wait([fila.enviar(), fila.enviar()]);

      expect(pedidos, hasLength(1));
    });

    test(
      'na volta do sinal espera um tempo sorteado antes de mandar',
      () async {
        guardarSemSinal(1, TipoDeItem.carimbo);

        await criarFila().aoVoltarOSinal();

        expect(esperas.single, lessThanOrEqualTo(const Duration(seconds: 120)));
        expect(pedidos, hasLength(1));
      },
    );

    test('itens com mais de 30 dias saem antes do envio', () async {
      guardarSemSinal(1, TipoDeItem.posicao);
      agora = agora.add(const Duration(days: 31));

      await criarFila().enviar();

      expect(pedidos, isEmpty);
      expect(banco.contar(), 0);
    });
  });
}
