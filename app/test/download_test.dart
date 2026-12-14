import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_da_luz/offline/banco.dart';
import 'package:rota_da_luz/offline/download.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_map_tiles_pmtiles/vector_map_tiles_pmtiles.dart';

import 'pacote_exemplo.dart';

void main() {
  group('armazenamento', () {
    late Directory pasta;
    late BancoDoPacote banco;
    setUp(() async {
      pasta = await Directory.systemTemp.createTemp('rota-');
      banco = BancoDoPacote(File('${pasta.path}/rota.sqlite'));
    });
    tearDown(() async {
      await banco.close();
      await pasta.delete(recursive: true);
    });
    DownloadDoPacote fonte(MockClientHandler handler) => DownloadDoPacote(
      banco,
      pasta,
      Uri.parse('https://exemplo.org/base/'),
      MockClient(handler),
    );
    test('reabre pacote e usa ETag em atualização sem mudanças', () async {
      expect(await banco.ler(), isNull);
      await banco.salvar(Pacote.ler(pacote(), 'W/"1"'));
      await banco.close();
      banco = BancoDoPacote(File('${pasta.path}/rota.sqlite'));
      final salvo = (await banco.ler())!;
      expect(salvo.etapas.single.destino, 'Destino');
      expect(salvo.locais.first.nome, 'Água');
      final origem = fonte((req) async {
        expect(req.headers['if-none-match'], 'W/"1"');
        expect(req.url.path, '/base/v1/route/package');
        return http.Response('', 304);
      });
      expect(await origem.atualizar(salvo, (_, _) {}), same(salvo));
    });
    test(
      'interrupção, retomada, hash e preservação quando map é null',
      () async {
        var tentativa = 0;
        final origem = fonte((req) async {
          if (req.url.path.endsWith('package')) {
            return http.Response(
              pacote(mapa: true),
              200,
              headers: {
                'etag': 'novo',
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          if (tentativa++ == 0) {
            return http.Response.bytes(bytes.take(2).toList(), 200);
          }
          expect(req.headers['range'], 'bytes=2-');
          expect(req.headers['if-range'], '"${hash.substring(0, 16)}"');
          return http.Response.bytes(
            bytes.skip(2).toList(),
            206,
            headers: {
              'content-range': 'bytes 2-${bytes.length - 1}/${bytes.length}',
            },
          );
        });
        await expectLater(
          origem.atualizar(null, (_, _) {}),
          throwsA(isA<HttpException>()),
        );
        expect(await banco.ler(), isNull);
        final novo = await origem.atualizar(null, expect);
        expect(await origem.arquivo(novo.mapa!).readAsBytes(), bytes);
        final provedor = await PmTilesVectorTileProvider.fromSource(
          origem.arquivo(novo.mapa!).path,
        );
        try {
          expect(await provedor.provide(TileIdentity(0, 0, 0)), tile);
        } finally {
          await provedor.archive.close();
        }
        final semMapa = fonte(
          (_) async => http.Response(
            pacote(),
            200,
            headers: {
              'etag': 'outra',
              'content-type': 'application/json; charset=utf-8',
            },
          ),
        );
        final atualizado = await semMapa.atualizar(novo, (_, _) {});
        expect(atualizado.mapa!.hash, hash);
        expect((await banco.ler())!.etag, 'outra');
      },
    );
    test(
      'reabre sem rede e só anuncia o PMTiles depois de verificar o arquivo',
      () async {
        final versao = Pacote.ler(pacote(mapa: true), 'v1');
        await banco.salvar(versao);
        await banco.close();
        banco = BancoDoPacote(File('${pasta.path}/rota.sqlite'));
        final salvo = (await banco.ler())!;
        var comRede = false;
        var integros = 0;
        final origem = fonte((req) async {
          if (!comRede) {
            if (req.headers['if-none-match'] == 'v1') integros++;
            throw const SocketException('sem sinal');
          }
          if (req.url.path.endsWith('package')) {
            expect(req.headers.containsKey('if-none-match'), isFalse);
            return http.Response(
              pacote(mapa: true),
              200,
              headers: {
                'etag': 'v1',
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          return http.Response.bytes(bytes, 200);
        });
        final arquivo = origem.arquivo(salvo.mapa!);
        final estados = <String?>[];
        Future<void> semRede() async {
          await expectLater(
            origem.atualizar(
              salvo,
              (_, _) {},
              aoVerificarMapa: () {
                estados.add(origem.mapaDisponivel?.hash);
              },
            ),
            throwsA(isA<SocketException>()),
          );
          expect((await banco.ler())!.etapas.single.destino, 'Destino');
        }

        await arquivo.writeAsBytes(bytes);
        await semRede();
        await arquivo.delete();
        await semRede();
        await arquivo.writeAsBytes(List.filled(bytes.length, 9));
        await semRede();
        expect(estados, [hash, null, null]);
        expect(integros, 1);
        comRede = true;
        final recuperado = await origem.atualizar(salvo, (_, _) {});
        expect(recuperado.etag, salvo.etag);
        expect(origem.mapaDisponivel!.hash, hash);
        expect(await arquivo.readAsBytes(), bytes);
      },
    );

    test('arquivo corrompido preserva versão anterior', () async {
      final anterior = Pacote.ler(pacote(), 'antes');
      await banco.salvar(anterior);
      final origem = fonte(
        (req) async => req.url.path.endsWith('package')
            ? http.Response(
                pacote(mapa: true),
                200,
                headers: {
                  'etag': 'novo',
                  'content-type': 'application/json; charset=utf-8',
                },
              )
            : http.Response.bytes(List.filled(bytes.length, 1), 200),
      );
      await expectLater(
        origem.atualizar(anterior, (_, _) {}),
        throwsFormatException,
      );
      expect((await banco.ler())!.etag, 'antes');
      expect(await File('${pasta.path}/$hash.pmtiles').exists(), isFalse);
    });
  });
}
