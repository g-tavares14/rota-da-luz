import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/offline/banco.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/offline/download.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/sessao.dart';

import 'avisos_exemplo.dart';

void main() {
  final mensageiro =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  for (final salvo in [false, true]) {
    test(
      'sincroniza ${salvo ? "ao abrir" : "após o download"} e quando a conexão volta',
      () async {
        final pasta = await Directory.systemTemp.createTemp('caminho-');
        mensageiro.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => pasta.path,
        );
        late MockStreamHandlerEventSink rede;
        mensageiro.setMockStreamHandler(
          const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
          MockStreamHandler.inline(onListen: (_, eventos) => rede = eventos),
        );
        final banco = BancoDoPacote.naMemoria();
        if (salvo) await banco.salvar(rotaDeTeste());
        final sessao = Sessao(cofre: CofreNaMemoria());
        final api = ClienteApi(
          clienteHttp: MockClient((_) async => fail('Não usa sessão.')),
        );
        var consultas = 0;
        final primeira = Completer<void>();
        final segunda = Completer<void>();
        final publico = MockClient((pedido) async {
          if (pedido.url.path == '/v1/route/package') {
            if (salvo) {
              expect(pedido.headers['If-None-Match'], 'v1');
              return http.Response('', 304);
            }
            return http.Response.bytes(
              utf8.encode(jsonEncode(rotaDeTeste().dados)),
              200,
              headers: {'etag': 'v1'},
            );
          }
          expect(pedido.url.path, '/v1/route/notices');
          if (++consultas == 1) {
            primeira.complete();
            return http.Response('', 503);
          }
          segunda.complete();
          return http.Response.bytes(
            utf8.encode(jsonEncode(resposta(avisos: []))),
            200,
          );
        });
        final app = Caminhada(sessao, ClienteDaSessao(api: api, sessao: sessao))
          ..download = DownloadDoPacote(
            banco,
            pasta,
            Uri.parse('https://teste.invalid'),
            publico,
          );

        Future<void> aguardarConsulta() async {
          final fim = Completer<void>();
          final avisos = app.avisos!;
          void verificar() {
            if (!avisos.consultando && !fim.isCompleted) fim.complete();
          }

          avisos.addListener(verificar);
          verificar();
          await fim.future.timeout(const Duration(seconds: 5));
          avisos.removeListener(verificar);
        }

        try {
          await app.iniciar();
          if (!salvo) {
            expect(app.avisos, isNull);
            expect(consultas, 0);
            await app.atualizar();
          }
          expect(app.pacote!.etag, 'v1');
          await primeira.future.timeout(const Duration(seconds: 5));
          await aguardarConsulta();
          expect(app.avisos!.falhou, isTrue);
          expect(app.erro, isNull);
          rede.success(['none']);
          rede.success(['wifi']);
          await segunda.future.timeout(const Duration(seconds: 5));
          await aguardarConsulta();
          expect(app.avisos!.copia!.itens, isEmpty);
          expect(consultas, 2);
          expect((await banco.ler())!.etag, 'v1');
        } finally {
          app.dispose();
          sessao.dispose();
          api.fechar();
          publico.close();
          await pasta.delete(recursive: true);
        }
      },
    );
  }
}
