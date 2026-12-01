import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/rota/geometria_da_rota.dart';

/// Rota de teste com [n] pontos entre Mogi das Cruzes e Aparecida, com
/// curvas para não ser uma reta.
List<PontoGeo> rotaDeTeste(int n) => [
  for (var i = 0; i < n; i++)
    PontoGeo(
      -23.523 + 0.67 * i / (n - 1) + 0.004 * math.sin(i / 40),
      -46.188 + 0.95 * i / (n - 1),
    ),
];

/// Distância em metros pela fórmula de haversine, para conferir a projeção.
double haversine(PontoGeo a, PontoGeo b) {
  const raio = 6371000.0;
  double rad(double g) => g * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLon = rad(b.lon - a.lon);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * raio * math.asin(math.sqrt(h));
}

void main() {
  group('GeometriaDaRota', () {
    test('precisa de pelo menos dois pontos', () {
      expect(
        () => GeometriaDaRota(const [PontoGeo(-23.5, -46.1)]),
        throwsArgumentError,
      );
    });

    test('comprimento fica a menos de 1% do haversine', () {
      final pontos = rotaDeTeste(2000);
      var real = 0.0;
      for (var i = 1; i < pontos.length; i++) {
        real += haversine(pontos[i - 1], pontos[i]);
      }
      final rota = GeometriaDaRota(pontos);

      expect(rota.trechos, 1999);
      expect((rota.comprimento - real).abs() / real, lessThan(0.01));
    });

    test('um ponto do GPX está na rota, com os metros já andados', () {
      final pontos = rotaDeTeste(2000);
      final rota = GeometriaDaRota(pontos);

      final achada = rota.localizar(pontos[1000]);

      expect(achada.distanciaDaRota, lessThan(0.01));
      expect(achada.foraDaRota(), isFalse);
      var real = 0.0;
      for (var i = 1; i <= 1000; i++) {
        real += haversine(pontos[i - 1], pontos[i]);
      }
      expect((achada.metrosFeitos - real).abs() / real, lessThan(0.01));
      expect(achada.trecho, anyOf(999, 1000));
    });

    test('a 150 m da rota, a pessoa está fora dela', () {
      final rota = GeometriaDaRota(const [
        PontoGeo(-23.0, -46.0),
        PontoGeo(-23.0, -45.99),
      ]);
      // 150 m ao norte do meio do trecho.
      final achada = rota.localizar(
        const PontoGeo(-23.0 + 150 / 111320, -45.995),
      );

      expect(achada.trecho, 0);
      expect(achada.distanciaDaRota, closeTo(150, 1));
      expect(achada.foraDaRota(), isTrue);
      expect(achada.foraDaRota(limite: 200), isFalse);
      expect(achada.metrosFeitos, closeTo(rota.comprimento / 2, 1));
    });

    test('antes do começo, fica no primeiro ponto', () {
      final rota = GeometriaDaRota(const [
        PontoGeo(-23.0, -46.0),
        PontoGeo(-23.0, -45.99),
      ]);

      final achada = rota.localizar(const PontoGeo(-23.0, -46.001));

      expect(achada.metrosFeitos, 0);
      expect(achada.distanciaDaRota, closeTo(102, 1));
    });
  });

  group('CursorNaRota', () {
    test('acha o mesmo que a procura na rota toda numa caminhada', () {
      final pontos = rotaDeTeste(20000);
      final rota = GeometriaDaRota(pontos);
      final cursor = CursorNaRota(rota);
      final sorteio = math.Random(7);

      for (var i = 0; i < pontos.length; i += 25) {
        // Até ~20 m de erro do GPS.
        final gps = PontoGeo(
          pontos[i].lat + (sorteio.nextDouble() - 0.5) * 0.0004,
          pontos[i].lon + (sorteio.nextDouble() - 0.5) * 0.0004,
        );
        final pelaJanela = cursor.atualizar(gps);
        final pelaRotaToda = rota.localizar(gps);

        expect(pelaJanela.trecho, pelaRotaToda.trecho, reason: 'ponto $i');
        expect(pelaJanela.metrosFeitos, pelaRotaToda.metrosFeitos);
      }
    });

    test('quem reaparece longe é procurado na rota toda', () {
      final pontos = rotaDeTeste(20000);
      final rota = GeometriaDaRota(pontos);
      final cursor = CursorNaRota(rota)..atualizar(pontos[100]);

      final achada = cursor.atualizar(pontos[15000]);

      expect(achada.trecho, anyOf(14999, 15000));
      expect(achada.distanciaDaRota, lessThan(0.01));
      expect(cursor.ultima, same(achada));
    });

    test('a janela fica dentro da rota nas pontas', () {
      final pontos = rotaDeTeste(30);
      final cursor = CursorNaRota(GeometriaDaRota(pontos), janela: 50);

      expect(cursor.atualizar(pontos.first).trecho, 0);
      expect(cursor.atualizar(pontos.last).trecho, 28);
    });
  });
}
