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

class _Ponto implements NaRota {
  const _Ponto(this.nome, this.metro, {this.agua = false});

  final String nome;
  @override
  final double metro;
  final bool agua;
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

    test('o índice é idêntico à projeção linear, inclusive fora da rota', () {
      final sorteio = math.Random(998);
      for (final n in [129, 130, 256, 257, 2000, 13146]) {
        final pontos = rotaDeTeste(n);
        final rota = GeometriaDaRota(pontos);
        for (var i = 0; i < 100; i++) {
          final base = pontos[sorteio.nextInt(n)];
          final erro = i % 3 == 0 ? 0.0 : (i.isEven ? 0.005 : 0.5);
          final gps = PontoGeo(
            base.lat + erro * (sorteio.nextDouble() - 0.5),
            base.lon + erro * (sorteio.nextDouble() - 0.5),
          );
          final linear = rota.procurar(gps, 0, rota.trechos - 1);
          final achada = rota.localizar(gps);
          expect(achada.trecho, linear.trecho);
          expect(achada.metrosFeitos, linear.metrosFeitos);
          expect(achada.distanciaDaRota, linear.distanciaDaRota);
          expect(achada.foraDaRota(), linear.foraDaRota());
        }
      }
    });

    test('empate entre folhas: vence o menor trecho, mesmo degenerado', () {
      // A segunda caixa contém a consulta e é visitada primeiro. A primeira
      // empata com ela a um grau do Equador, com vários segmentos de tamanho 0.
      final rota = GeometriaDaRota([
        ...List.filled(130, const PontoGeo(1, 0)),
        const PontoGeo(2, 0),
        const PontoGeo(2, 3),
        const PontoGeo(-1, 3),
        ...List.filled(126, const PontoGeo(-1, 0)),
      ]);
      final achada = rota.localizar(const PontoGeo(0, 0));
      expect(achada.trecho, 0);
      expect(achada.metrosFeitos, 0);
      expect(achada.distanciaDaRota, 111320);
    });

    test('no cruzamento, o cursor mantém o trecho da volta pela janela', () {
      final rota = GeometriaDaRota([
        const PontoGeo(0, -1),
        const PontoGeo(0, 1),
        ...List.filled(200, const PontoGeo(2, 2)),
        const PontoGeo(1, 0),
        const PontoGeo(-1, 0),
      ]);
      final cursor = CursorNaRota(rota)..atualizar(const PontoGeo(0.5, 0));
      const cruzamento = PontoGeo(0, 0);
      expect(rota.localizar(cruzamento).trecho, 0);
      expect(cursor.atualizar(cruzamento).trecho, rota.trechos - 1);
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

  group('PontosNaRota', () {
    final pontos = PontosNaRota(const [
      _Ponto('Pouso', 9000),
      _Ponto('Bica', 1200, agua: true),
      _Ponto('Carimbo', 5000),
      _Ponto('Mercado', 5000, agua: true),
    ]);

    test('ordena pelo metro', () {
      expect(pontos.todos.map((p) => p.metro), [1200, 5000, 5000, 9000]);
    });

    test('o próximo é o primeiro em ou depois do metro', () {
      expect(pontos.proximo(0)?.nome, 'Bica');
      expect(pontos.proximo(1200)?.nome, 'Bica');
      expect(pontos.proximo(1201)?.metro, 5000);
      expect(pontos.proximo(9001), isNull);
    });

    test('o próximo pode filtrar pelo tipo', () {
      expect(pontos.proximo(1201, onde: (p) => p.agua)?.nome, 'Mercado');
      expect(pontos.proximo(5001, onde: (p) => p.agua), isNull);
    });

    test('entre devolve os pontos do intervalo', () {
      expect(pontos.entre(1000, 5000).map((p) => p.metro), [1200, 5000, 5000]);
      expect(pontos.entre(5001, 8999), isEmpty);
    });
  });
}
