import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_da_luz/api/cliente_api.dart';

import 'conferir_campo.dart';
import 'pacote_exemplo.dart';

void main() {
  final base = Uri.parse('https://exemplo.org/teste');
  MockClient api({bool mapa = true, bool retoma = true}) =>
      MockClient((req) async {
        expect(req.method, 'GET');
        expect(req.followRedirects, isFalse);
        if (req.url.path == '/teste/v1/route/package') {
          final dados = jsonDecode(pacote(mapa: mapa)) as Json;
          if (mapa) {
            (dados['map'] as Json).addAll({'min_zoom': 0, 'max_zoom': 0});
          }
          return http.Response(
            jsonEncode(dados),
            200,
            headers: {
              'etag': 'v1',
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        expect(req.url.path, '/teste/v1/route/map');
        if (retoma && req.headers.containsKey('range')) {
          expect(req.headers['range'], 'bytes=127-');
          expect(req.headers['if-range'], '"${hash.substring(0, 16)}"');
          return http.Response.bytes(
            bytes.sublist(127),
            206,
            headers: {
              'content-range': 'bytes 127-${bytes.length - 1}/${bytes.length}',
            },
          );
        }
        return http.Response.bytes(bytes, 200);
      });

  test(
    'ensaio sintético retoma o mapa e lê o PMTiles após reabrir o banco',
    () async {
      expect((await conferirCampo(base, api(), zoom: 0)).mapa!.hash, hash);
    },
  );
  test('ensaio recusa API sem mapa ou que ignora a retomada', () async {
    await expectLater(conferirCampo(base, api(mapa: false)), throwsStateError);
    await expectLater(
      conferirCampo(base, api(retoma: false)),
      throwsStateError,
    );
  });
}
