import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/falha_da_api.dart';

/// Um pedido que chegou no servidor falso.
typedef PedidoRecebido = ({
  String metodo,
  String caminho,
  HttpHeaders cabecalhos,
  String corpo,
});

/// Servidor HTTP de verdade no próprio computador, que guarda os pedidos e
/// responde com [responder].
class ServidorFalso {
  ServidorFalso._(this._servidor);

  final HttpServer _servidor;
  final pedidos = <PedidoRecebido>[];
  late Future<void> Function(HttpRequest pedido) responder;

  Uri get endereco => Uri.parse('http://127.0.0.1:${_servidor.port}');

  static Future<ServidorFalso> iniciar() async {
    final servidor = ServidorFalso._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    servidor._servidor.listen((pedido) async {
      servidor.pedidos.add((
        metodo: pedido.method,
        caminho: pedido.uri.toString(),
        cabecalhos: pedido.headers,
        corpo: await utf8.decodeStream(pedido),
      ));
      await servidor.responder(pedido);
    });
    return servidor;
  }

  /// Responde com [status] e [corpo]. Um [corpo] que não é texto vira JSON.
  void responderCom(
    int status,
    Object? corpo, {
    String? redirecionarPara,
    String? retryAfter,
  }) {
    responder = (pedido) async {
      final resposta = pedido.response..statusCode = status;
      if (redirecionarPara != null) {
        resposta.headers.set(HttpHeaders.locationHeader, redirecionarPara);
      }
      if (retryAfter != null) {
        resposta.headers.set(HttpHeaders.retryAfterHeader, retryAfter);
      }
      if (corpo is String) {
        resposta.headers.contentType = ContentType.html;
        resposta.add(utf8.encode(corpo));
      } else if (corpo != null) {
        resposta.headers.contentType = ContentType.json;
        resposta.add(utf8.encode(jsonEncode(corpo)));
      }
      await resposta.close();
    };
  }

  Future<void> parar() => _servidor.close(force: true);
}

Matcher _erroDaApi(int status, String codigo) => throwsA(
  isA<ErroDaApi>()
      .having((e) => e.status, 'status', status)
      .having((e) => e.codigo, 'codigo', codigo),
);

Matcher _semResposta(MotivoSemResposta motivo) =>
    throwsA(isA<SemResposta>().having((e) => e.motivo, 'motivo', motivo));

void main() {
  late ServidorFalso servidor;
  late ClienteApi cliente;

  ClienteApi criarCliente({
    Uri? endereco,
    Duration tempoLimite = const Duration(seconds: 5),
  }) {
    final novo = ClienteApi(
      endereco: endereco ?? servidor.endereco,
      tempoLimite: tempoLimite,
    );
    addTearDown(novo.fechar);
    return novo;
  }

  setUp(() async {
    servidor = await ServidorFalso.iniciar();
    addTearDown(servidor.parar);
    cliente = criarCliente();
  });

  group('Pedido', () {
    test('POST manda e recebe JSON com acento', () async {
      servidor.responderCom(201, {'id': 'abc', 'nome': 'João'});

      final resposta = await cliente.post(
        '/v1/verifications',
        corpo: {'channel': 'sms', 'nome': 'Conceição'},
      );

      expect(resposta, {'id': 'abc', 'nome': 'João'});
      final pedido = servidor.pedidos.single;
      expect(pedido.metodo, 'POST');
      expect(pedido.caminho, '/v1/verifications');
      expect(jsonDecode(pedido.corpo), {'channel': 'sms', 'nome': 'Conceição'});
      // A API recusa com 415 o que não vem como application/json.
      expect(pedido.cabecalhos.contentType?.mimeType, 'application/json');
      expect(pedido.cabecalhos.value('accept'), 'application/json');
      expect(pedido.cabecalhos.value('authorization'), isNull);
    });

    test('com token, manda o Authorization', () async {
      servidor.responderCom(200, {'account': <String, Object?>{}});
      await cliente.get('/v1/me', token: 'rdl_at_abc');

      final pedido = servidor.pedidos.single;
      expect(pedido.metodo, 'GET');
      expect(pedido.cabecalhos.value('authorization'), 'Bearer rdl_at_abc');
      expect(pedido.cabecalhos.contentType, isNull);
      expect(pedido.corpo, isEmpty);
    });

    test('PUT manda o corpo e o token', () async {
      servidor.responderCom(200, {'ok': true});
      await cliente.put(
        '/v1/me/profile',
        corpo: {'travel_mode': 'walk'},
        token: 'rdl_at_abc',
      );

      final pedido = servidor.pedidos.single;
      expect(pedido.metodo, 'PUT');
      expect(jsonDecode(pedido.corpo), {'travel_mode': 'walk'});
      expect(pedido.cabecalhos.value('authorization'), 'Bearer rdl_at_abc');
    });

    test('DELETE com 204 devolve um objeto vazio', () async {
      servidor.responderCom(204, null);
      expect(
        await cliente.delete('/v1/sessions/current', token: 'rdl_at_abc'),
        isEmpty,
      );
      expect(servidor.pedidos.single.metodo, 'DELETE');
    });

    test('o endereço pode ter caminho, com ou sem barra no fim', () async {
      servidor.responderCom(200, {'ok': true});
      for (final caminho in ['/api', '/api/']) {
        final comCaminho = criarCliente(
          endereco: servidor.endereco.replace(path: caminho),
        );
        await comCaminho.get('/v1/me');
        expect(servidor.pedidos.last.caminho, '/api/v1/me');
      }
    });

    test('o caminho não troca o servidor nem cria parâmetros', () async {
      servidor.responderCom(200, {'ok': true});
      await cliente.get('//outro.exemplo.com/v1/me?x=1');
      expect(
        servidor.pedidos.single.caminho,
        endsWith('outro.exemplo.com/v1/me%3Fx=1'),
      );
    });
  });

  group('Erro da API', () {
    test('vira ErroDaApi com a mensagem e os extras', () async {
      servidor.responderCom(422, {
        'error': 'invalid_profile',
        'message': 'Confira os campos marcados.',
        'fields': {'cpf': 'Esse CPF não existe. Confira os números.'},
      });

      final pedido = cliente.put('/v1/me/profile', corpo: {});
      await expectLater(pedido, _erroDaApi(422, 'invalid_profile'));
      await expectLater(
        pedido,
        throwsA(
          isA<ErroDaApi>()
              .having((e) => e.mensagem, 'mensagem', contains('marcados'))
              .having((e) => e.campos, 'campos', {
                'cpf': 'Esse CPF não existe. Confira os números.',
              })
              .having((e) => e.passageira, 'passageira', isFalse),
        ),
      );
    });

    test('401 e 500 continuam diferentes', () async {
      servidor.responderCom(401, {
        'error': 'session_revoked',
        'message': 'Sua sessão terminou.',
      });
      await expectLater(
        cliente.post('/v1/sessions/refresh', corpo: {}),
        _erroDaApi(401, 'session_revoked'),
      );

      servidor.responderCom(500, {
        'error': 'internal_error',
        'message': 'Algo deu errado do nosso lado.',
      });
      await expectLater(
        cliente.post('/v1/sessions/refresh', corpo: {}),
        throwsA(
          isA<ErroDaApi>().having((e) => e.passageira, 'passageira', isTrue),
        ),
      );
    });

    test('503 overloaded traz o Retry-After em esperarPor', () async {
      servidor.responderCom(503, {
        'error': 'overloaded',
        'message': 'Muita gente usando agora.',
      }, retryAfter: '5');

      await expectLater(
        cliente.get('/v1/me'),
        throwsA(
          isA<ErroDaApi>()
              .having((e) => e.status, 'status', 503)
              .having((e) => e.codigo, 'codigo', 'overloaded')
              .having((e) => e.passageira, 'passageira', isTrue)
              .having(
                (e) => e.esperarPor,
                'esperarPor',
                const Duration(seconds: 5),
              ),
        ),
      );
    });
  });

  group('Resposta que não é da API', () {
    for (final (nome, status, corpo) in <(String, int, Object?)>[
      ('proxy com a API fora do ar', 502, '<h1>Bad Gateway</h1>'),
      ('página de login do Wi-Fi', 200, '<h1>Bem-vindo ao Wi-Fi</h1>'),
      // Se virasse o 401 da API, a pessoa sairia da conta sem motivo.
      ('401 do Wi-Fi', 401, '<h1>Entre no Wi-Fi</h1>'),
      ('401 sem corpo', 401, null),
      ('sucesso sem corpo', 200, null),
      ('sucesso com uma lista', 200, [1, 2]),
      ('erro num sucesso', 200, 'null'),
      ('JSON com outro formato', 400, {'detail': 'Oi.'}),
    ]) {
      test(nome, () async {
        servidor.responderCom(status, corpo);
        await expectLater(
          cliente.get('/v1/me'),
          _semResposta(MotivoSemResposta.respostaEstranha),
        );
      });
    }

    test('texto que não é UTF-8', () async {
      servidor.responder = (pedido) async {
        pedido.response.add([0x22, 0xff, 0x22]);
        await pedido.response.close();
      };
      await expectLater(
        cliente.get('/v1/me'),
        _semResposta(MotivoSemResposta.respostaEstranha),
      );
    });

    test('não segue redirecionamento nem manda o token para ele', () async {
      final portal = await ServidorFalso.iniciar();
      addTearDown(portal.parar);
      portal.responderCom(200, {'ok': true});
      servidor.responderCom(
        302,
        null,
        redirecionarPara: '${portal.endereco}/login',
      );

      await expectLater(
        cliente.get('/v1/me', token: 'rdl_at_abc'),
        _semResposta(MotivoSemResposta.respostaEstranha),
      );
      expect(portal.pedidos, isEmpty);
    });
  });

  group('Sem resposta', () {
    test('servidor fora do ar', () async {
      await servidor.parar();
      await expectLater(
        cliente.get('/v1/me'),
        _semResposta(MotivoSemResposta.semConexao),
      );
    });

    test('a conexão cai antes da resposta', () async {
      servidor.responder = (pedido) async {
        final conexao = await pedido.response.detachSocket(writeHeaders: false);
        conexao.destroy();
      };
      await expectLater(
        cliente.post('/v1/verifications', corpo: {}),
        _semResposta(MotivoSemResposta.semConexao),
      );
    });

    test('a conexão cai no meio da resposta', () async {
      servidor.responder = (pedido) async {
        final conexao = await pedido.response.detachSocket(writeHeaders: false);
        conexao.write('HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\n{"a":');
        await conexao.flush();
        conexao.destroy();
      };
      await expectLater(
        cliente.get('/v1/me'),
        _semResposta(MotivoSemResposta.semConexao),
      );
    });

    test('a conexão segura falha', () async {
      final seguro = criarCliente(
        endereco: servidor.endereco.replace(scheme: 'https'),
      );
      await expectLater(
        seguro.get('/v1/me'),
        _semResposta(MotivoSemResposta.semConexao),
      );
      expect(servidor.pedidos, isEmpty);
    });

    for (final (nome, inicio) in [
      ('a resposta não começa', ''),
      (
        'a resposta para no meio',
        'HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\n{"a":',
      ),
    ]) {
      test('tempo esgotado fecha a conexão: $nome', () async {
        // Um socket puro, para ver quando o app fecha a conexão.
        final lento = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(lento.close);
        final fechou = Completer<void>();
        lento.listen((conexao) {
          conexao.write(inicio);
          conexao.listen(
            (_) {},
            onError: (Object _) {},
            onDone: () {
              conexao.destroy();
              fechou.complete();
            },
          );
        });

        final apressado = criarCliente(
          endereco: Uri.parse('http://127.0.0.1:${lento.port}'),
          tempoLimite: const Duration(milliseconds: 300),
        );
        await expectLater(
          apressado.get('/v1/me'),
          _semResposta(MotivoSemResposta.tempoEsgotado),
        );
        await fechou.future.timeout(const Duration(seconds: 5));
      });
    }
  });
}
