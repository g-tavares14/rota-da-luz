import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/avisos/avisos_da_rota.dart';
import 'package:rota_da_luz/avisos/banco_de_avisos.dart';
import 'package:rota_da_luz/avisos/publicacoes.dart';

import 'avisos_exemplo.dart';

const falhaDeGravacao = '''
  CREATE TRIGGER falha AFTER INSERT ON avisos
    BEGIN SELECT RAISE(ABORT, 'sem espaço'); END
''';

http.Response _ok(Json dados) =>
    http.Response.bytes(utf8.encode(jsonEncode(dados)), 200);

void main() {
  test('publicação vale apenas nos trechos da rota que ainda correspondem', () {
    final conjunto = Publicacoes.ler(resposta(), consulta);
    expect(conjunto.diverge(rotaDeTeste()), isFalse);
    for (final pacote in [
      rotaDeTeste(versao: 2),
      rotaDeTeste(mudarOrigem: 4),
      rotaDeTeste(mudarDestino: 7),
    ]) {
      expect(conjunto.diverge(pacote), isTrue);
      expect(conjunto.ativos(pacote, consulta).single.etapas, [5, 6]);
    }
    for (final pacote in [
      rotaDeTeste(mudarOrigem: 5),
      rotaDeTeste(mudarDestino: 6),
    ]) {
      expect(conjunto.diverge(pacote), isTrue);
      expect(conjunto.ativos(pacote, consulta), isEmpty);
    }
    expect(
      conjunto.ativos(rotaDeTeste(), DateTime.utc(2026, 12, 14, 23)),
      isEmpty,
    );
  });

  test('limites Unicode, espaços externos, fuso e validade máxima', () {
    final aviso = publicacao(fim: '2026-12-21T11:59:00.123456-03:00')
      ..['title'] = '  ${'☔' * 80} '
      ..['message'] = '🌧' * 160;
    final item = Publicacoes.ler(
      resposta(avisos: [aviso]),
      consulta,
    ).itens.single;
    expect(item.titulo, '☔' * 80);
    expect(item.mensagem.runes, hasLength(160));
    expect(item.vencimento, DateTime.utc(2026, 12, 21, 14, 59, 0, 123, 456));
  });

  test(
    'rejeita a resposta inteira, inclusive quando só o último aviso é inválido',
    () {
      final outro = publicacao()
        ..['id'] = 'b30980bf-ebe9-4006-879e-456f37815436';
      for (final dados in [
        null,
        <Json>[],
        resposta()..['route_version'] = 0,
        resposta()..['stages'] = [],
        resposta()..['stages'] = [trecho(1), trecho(1)],
        resposta()..['stages'] = [trecho(1)..['start_town'] = ' '],
        resposta()..['stages'] = [trecho(1)..['end_town'] = null],
        resposta()..['author'] = 'equipe',
        resposta()..['notices'] = null,
        resposta(avisos: [publicacao(), publicacao()]),
        for (final campo in <Json>[
          {'id': 'x'},
          {'stages': []},
          {
            'stages': [5, 5],
          },
          {
            'stages': [5, 8],
          },
          {
            'stages': ['5'],
          },
          {
            'stages': [5.0],
          },
          {'kind': 'outro'},
          {'title': '  '},
          {'message': null},
          {'title': 'a' * 81},
          {'message': 'a' * 161},
          {'published_at': '2026-12-14T10:00:00'},
          {'expires_at': '2026-12-14T10:00:00+03:72'},
          {'expires_at': '2026-12-14T24:00:00Z'},
          {'expires_at': '2026-11-31T14:00:00Z'},
          {'expires_at': outro['published_at']},
          {'expires_at': '2026-12-21T14:59:00.123457Z'},
          {'autor': 'equipe'},
        ])
          resposta(
            avisos: [
              publicacao(),
              {...outro, ...campo},
            ],
          ),
      ]) {
        expect(
          () => Publicacoes.ler(dados, consulta),
          throwsFormatException,
          reason: '$dados',
        );
      }
    },
  );

  test('SQLite: interrupção reverte tudo e uma consulta vazia sobrevive à reabertura', () async {
    final pasta = await Directory.systemTemp.createTemp('avisos-');
    final arquivo = File('${pasta.path}/avisos.sqlite');
    var banco = BancoDeAvisos(arquivo);
    try {
      expect(await banco.ler(), isNull);
      await banco.salvar(resposta(), consulta);
      await banco.customStatement(falhaDeGravacao);
      final depois = consulta.add(const Duration(minutes: 1));
      final vazia = resposta(avisos: [])..['route_version'] = 2;
      await expectLater(
        banco.salvar(vazia, depois),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'falha',
            contains('sem espaço'),
          ),
        ),
      );
      await banco.close();
      banco = BancoDeAvisos(arquivo);
      final antiga = (await banco.ler())!;
      expect(antiga.consulta, consulta);
      expect(antiga.versao, 1);
      expect(antiga.itens.single.titulo, 'Chuva forte');
      await banco.customStatement('DROP TRIGGER falha');
      await banco.salvar(vazia, depois);
      await banco.close();
      banco = BancoDeAvisos(arquivo);
      final nova = (await banco.ler())!;
      expect(nova.consulta, depois);
      expect(nova.versao, 2);
      expect(nova.itens, isEmpty);
    } finally {
      await banco.close();
      await pasta.delete(recursive: true);
    }
  });

  test(
    'rede, API, JSON e gravação falham sem apagar a cópia anterior',
    () async {
      final banco = BancoDeAvisos.naMemoria();
      await banco.salvar(resposta(), consulta);
      var tentativa = 0;
      final api = ClienteApi(
        clienteHttp: MockClient((pedido) async {
          expect(pedido.method, 'GET');
          expect(pedido.url.path, '/v1/route/notices');
          expect(pedido.url.hasQuery, isFalse);
          expect(pedido.bodyBytes, isEmpty);
          expect(pedido.headers.containsKey('Authorization'), isFalse);
          expect(pedido.headers.containsKey('Cookie'), isFalse);
          return switch (++tentativa) {
            1 => throw http.ClientException('sem sinal'),
            2 => http.Response('', 404),
            3 => http.Response(
              '{"error":"session_expired","message":"x"}',
              401,
            ),
            4 => http.Response('', 503),
            5 => http.Response('{"route_version":', 200),
            6 => _ok(resposta(avisos: [publicacao(), publicacao()])),
            7 => http.Response.bytes(
              utf8.encode(jsonEncode(resposta(avisos: []))),
              206,
            ),
            _ => _ok(resposta(avisos: [])),
          };
        }),
      );
      final app = AvisosDaRota(
        banco,
        api,
        relogio: () => consulta.add(const Duration(minutes: 3)),
      );
      try {
        for (var i = 0; i < 8; i++) {
          if (i == 7) await banco.customStatement(falhaDeGravacao);
          await app.atualizar();
          expect(app.falhou, isTrue);
          expect(app.copia!.consulta, consulta);
          expect(app.ativos(rotaDeTeste()).single.titulo, 'Chuva forte');
          expect((await banco.ler())!.itens, hasLength(1));
        }
        await banco.customStatement('DROP TRIGGER falha');
        await app.atualizar();
        expect(app.falhou, isFalse);
        expect(app.copia!.consulta, isNot(consulta));
        expect(app.ativos(rotaDeTeste()), isEmpty);
        expect((await banco.ler())!.itens, isEmpty);
        expect(tentativa, 9);
      } finally {
        app.dispose();
        api.fechar();
      }
    },
  );

  testWidgets(
    'consulta única, variação em torno de 5 min e pausa em segundo plano',
    (tester) async {
      final banco = BancoDeAvisos.naMemoria();
      final inicial = Completer<http.Response>();
      var pedidos = 0;
      final api = ClienteApi(
        clienteHttp: MockClient((_) async {
          if (++pedidos == 1) return inicial.future;
          return _ok(resposta());
        }),
      );
      final app = AvisosDaRota(banco, api, relogio: () => consulta);
      try {
        final espera = app.atualizar();
        await tester.pump();
        await app.atualizar();
        expect(app.consultando, isTrue);
        expect(pedidos, 1);
        inicial.complete(_ok(resposta()));
        await espera;
        await tester.pump(const Duration(seconds: 284));
        expect(pedidos, 1);
        await tester.pump(const Duration(seconds: 32));
        expect(pedidos, 2);
        app.primeiroPlano(false);
        await tester.pump(const Duration(minutes: 12));
        await app.atualizar();
        expect(pedidos, 2);
        app.primeiroPlano(true);
        await tester.pump();
        expect(pedidos, 3);
      } finally {
        app.dispose();
        api.fechar();
      }
    },
  );
}
