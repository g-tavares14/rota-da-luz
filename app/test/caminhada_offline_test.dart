import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:rota_da_luz/rota/geometria_da_rota.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/credenciais.dart';
import 'package:rota_da_luz/sessao/sessao.dart';

import 'pacote_exemplo.dart';

void main() {
  testWidgets('GPS desligado, recusa e permissão durante o uso', (
    tester,
  ) async {
    final sessao = Sessao(
      cofre: CofreNaMemoria(),
      credenciais: Credenciais(
        tokenDeAcesso: 'a',
        tokenDeRenovacao: 'b',
        contaId: 'teste',
        cadastroCompleto: true,
        acessoVenceEm: DateTime.utc(2030),
        renovacaoVenceEm: DateTime.utc(2030),
      ),
    );
    final api = ClienteApi();
    final app = Caminhada(sessao, ClienteDaSessao(api: api, sessao: sessao));
    addTearDown(() {
      app.dispose();
      api.fechar();
      sessao.dispose();
    });
    var ativo = false;
    var permissao = 0;
    var pedidos = 0;
    Completer<int>? resposta;
    var consultaPendente = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (chamada) async {
        switch (chamada.method) {
          case 'isLocationServiceEnabled':
            return ativo;
          case 'checkPermission':
            if (resposta != null) {
              consultaPendente = true;
              return await resposta.future;
            }
            return permissao;
          case 'requestPermission':
            pedidos++;
            return 1;
          default:
            return false;
        }
      },
    );
    await app.localizar();
    expect(app.servicoDesligado, isTrue);
    await app.localizar(pedir: true);
    expect(pedidos, 0);
    await app.configurarGps();
    expect(app.situacao, contains('ajustes'));
    ativo = true;
    await app.localizar();
    expect(pedidos, 0);
    expect(app.situacao, contains('Consulta manual'));
    await app.configurarGps();
    expect(pedidos, 1);
    expect(app.ajustes, isTrue);
    permissao = 2;
    await app.localizar();
    expect(app.situacao, contains('permitida'));
    expect(app.ajustes, isFalse);

    // A consulta foi iniciada por um toque, mas a tela já não está ativa.
    resposta = Completer<int>();
    final tentativa = app.localizar(pedir: true);
    await tester.pump();
    expect(consultaPendente, isTrue);
    app.didChangeAppLifecycleState(AppLifecycleState.paused);
    resposta.complete(0);
    await tentativa;
    expect(pedidos, 1);
  });

  test('projeção no GPX provisório de Mogi a Aparecida', () async {
    final texto = await File('../api/data/rota-provisoria/rota-provisoria.gpx')
        .readAsString();
    final pontos = RegExp(r'<trkpt lat="([^"]+)" lon="([^"]+)"')
        .allMatches(texto)
        .map((m) => PontoGeo(double.parse(m[1]!), double.parse(m[2]!)))
        .toList();
    final geometria = GeometriaDaRota(pontos);
    final cursor = CursorNaRota(geometria);
    expect(cursor.atualizar(pontos.first).metrosFeitos, 0);
    expect(
      cursor.atualizar(pontos[pontos.length ~/ 2]).distanciaDaRota,
      lessThan(1),
    );
    expect(
      cursor.atualizar(pontos.last).metrosFeitos,
      closeTo(geometria.comprimento, 1),
    );
  });

  for (final limite in [80, 300]) {
    test('o desvio segue o limite de $limite m do pacote e a precisão', () {
      final dados = jsonDecode(pacote()) as Map<String, dynamic>;
      final rota = dados['route'] as Map<String, dynamic>;
      rota['provisional'] = limite == 300;
      rota['off_route_m'] = limite;
      final estado = Progresso(Pacote.ler(jsonEncode(dados), 'v1'));
      void ler(int metros, [double precisao = 5]) =>
          estado.atualizar(PontoGeo(metros / 111320, 0.0005), precisao);

      ler(limite + 2);
      ler(limite + 2);
      expect(estado.desvio, isFalse);
      ler(limite + 10);
      ler(limite + 10, limite / 2 + 1);
      ler(limite + 10);
      expect(
        estado.desvio,
        isFalse,
        reason: 'a amostra ruim interrompe a sequência',
      );
      ler(limite + 10);
      expect(estado.desvio, isTrue);
      ler(limite - 2);
      expect(estado.desvio, isTrue, reason: 'ainda na faixa de incerteza');
      ler(limite - 10);
      expect(estado.desvio, isFalse);
    });
  }

  test('posição, imprecisão, desvio confirmado e retorno', () {
    final estado = Progresso(Pacote.ler(pacote(), 'abc'));
    estado.atualizar(const PontoGeo(0, 0.0005), 5);
    expect(estado.metros, closeTo(55.5, 0.1));
    const fora = PontoGeo(0.002, 0.0005);
    estado.atualizar(fora, 90);
    expect(estado.gps!.lat, 0);
    estado.atualizar(fora, 5);
    expect(estado.desvio, isFalse);
    estado.atualizar(fora, 5);
    expect(estado.desvio, isTrue);
    estado.atualizar(const PontoGeo(0, 0), 5);
    expect(estado.desvio, isFalse);
  });
}
