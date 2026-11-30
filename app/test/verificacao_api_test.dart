import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/falha_da_api.dart';
import 'package:rota_da_luz/api/verificacao_api.dart';

void main() {
  VerificacaoApi criarApi(MockClientHandler responder) {
    final cliente = ClienteApi(
      endereco: Uri.parse('http://teste.local'),
      clienteHttp: MockClient(responder),
    );
    addTearDown(cliente.fechar);
    return VerificacaoApi(cliente);
  }

  group('VerificacaoApi.pedirCodigo', () {
    test('manda POST /v1/verifications por SMS e lê a resposta', () async {
      http.Request? recebido;
      final api = criarApi((pedido) async {
        recebido = pedido;
        return http.Response(
          jsonEncode({
            'id': '0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c',
            'channel': 'sms',
            'masked_destination': '(12) 9****-4567',
            'expires_at': '2027-03-10T09:10:00Z',
            'resend_at': '2027-03-10T09:01:00Z',
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final enviada = await api.pedirCodigo(
        canal: CanalDeVerificacao.sms,
        destino: '(12) 99123-4567',
      );

      expect(recebido?.method, 'POST');
      expect(recebido?.url.path, '/v1/verifications');
      expect(jsonDecode(recebido!.body), {
        'channel': 'sms',
        'destination': '(12) 99123-4567',
        'purpose': 'app_login',
      });
      expect(enviada.id, '0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c');
      expect(enviada.canal, CanalDeVerificacao.sms);
      expect(enviada.destinoMascarado, '(12) 9****-4567');
      expect(enviada.expiraEm, DateTime.utc(2027, 3, 10, 9, 10));
      expect(enviada.reenviarEm, DateTime.utc(2027, 3, 10, 9, 1));
    });

    test('manda POST /v1/verifications por e-mail', () async {
      Map<String, Object?>? corpoEnviado;
      final api = criarApi((pedido) async {
        corpoEnviado = jsonDecode(pedido.body) as Map<String, Object?>;
        return http.Response(
          jsonEncode({
            'id': '123',
            'channel': 'email',
            'masked_destination': 'a***@email.com',
            'expires_at': '2027-03-10T09:10:00Z',
            'resend_at': '2027-03-10T09:01:00Z',
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final enviada = await api.pedirCodigo(
        canal: CanalDeVerificacao.email,
        destino: 'ana@email.com',
      );

      expect(corpoEnviado, {
        'channel': 'email',
        'destination': 'ana@email.com',
        'purpose': 'app_login',
      });
      expect(enviada.canal, CanalDeVerificacao.email);
      expect(enviada.destinoMascarado, 'a***@email.com');
    });

    test('repassa o ErroDaApi devolvido pelo servidor', () async {
      final api = criarApi((_) async {
        return http.Response(
          jsonEncode({
            'error': 'resend_too_soon',
            'message': 'Espere 0:42 para pedir outro código.',
            'resend_at': '2027-03-10T09:01:00Z',
          }),
          429,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      await expectLater(
        api.pedirCodigo(
          canal: CanalDeVerificacao.sms,
          destino: '(12) 99123-4567',
        ),
        throwsA(
          isA<ErroDaApi>()
              .having((e) => e.status, 'status', 429)
              .having((e) => e.codigo, 'codigo', 'resend_too_soon')
              .having(
                (e) => e.mensagem,
                'mensagem',
                'Espere 0:42 para pedir outro código.',
              ),
        ),
      );
    });

    test(
      'resposta 201 incompleta vira SemResposta(respostaEstranha)',
      () async {
        final api = criarApi((_) async {
          return http.Response(
            jsonEncode({'id': '123', 'channel': 'sms'}),
            201,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        await expectLater(
          api.pedirCodigo(
            canal: CanalDeVerificacao.sms,
            destino: '(12) 99123-4567',
          ),
          throwsA(
            isA<SemResposta>().having(
              (e) => e.motivo,
              'motivo',
              MotivoSemResposta.respostaEstranha,
            ),
          ),
        );
      },
    );
  });

  group('VerificacaoEnviada.esperaParaReenviar', () {
    final enviada = VerificacaoEnviada(
      id: '123',
      canal: CanalDeVerificacao.sms,
      destinoMascarado: '(12) 9****-4567',
      expiraEm: DateTime.utc(2027, 3, 10, 9, 10),
      reenviarEm: DateTime.utc(2027, 3, 10, 9, 1),
    );

    test('arredonda para cima em segundos', () {
      final agora = DateTime.utc(2027, 3, 10, 9, 0, 30, 400);
      expect(
        enviada.esperaParaReenviar(agora: agora),
        const Duration(seconds: 30),
      );
    });

    test('nunca passa de 60 s, mesmo com o relógio do celular atrasado', () {
      final atrasado = DateTime.utc(2027, 3, 10, 8, 50);
      expect(enviada.esperaParaReenviar(agora: atrasado), intervaloDeReenvio);
    });

    test('compara horários em fusos diferentes', () {
      final local = DateTime.utc(2027, 3, 10, 9, 0, 45).toLocal();
      expect(
        enviada.esperaParaReenviar(agora: local),
        const Duration(seconds: 15),
      );
    });

    test('devolve zero quando o prazo já passou', () {
      final depois = DateTime.utc(2027, 3, 10, 9, 1, 5);
      expect(enviada.esperaParaReenviar(agora: depois), Duration.zero);
    });
  });
}
