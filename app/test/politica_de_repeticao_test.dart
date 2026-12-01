import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/fila/politica_de_repeticao.dart';

void main() {
  group('PoliticaDeRepeticao', () {
    final politica = PoliticaDeRepeticao(Random(1));

    test('a exponencial fica entre 0 e 2 s × 2^tentativa', () {
      for (var tentativa = 1; tentativa <= 8; tentativa++) {
        final teto = Duration(seconds: 2 * (1 << tentativa));
        for (var i = 0; i < 50; i++) {
          final espera = politica.exponencial(tentativa);
          expect(espera, greaterThanOrEqualTo(Duration.zero));
          expect(espera, lessThanOrEqualTo(teto));
        }
      }
    });

    test('a exponencial para em 15 min', () {
      for (var i = 0; i < 200; i++) {
        expect(
          politica.exponencial(40),
          lessThanOrEqualTo(const Duration(minutes: 15)),
        );
      }
    });

    test('a exponencial espalha os celulares', () {
      final esperas = {for (var i = 0; i < 100; i++) politica.exponencial(6)};

      expect(esperas.length, greaterThan(90));
    });

    test('o Retry-After ganha até 10% a mais', () {
      for (var i = 0; i < 100; i++) {
        final espera = politica.comRetryAfter(const Duration(seconds: 30));
        expect(espera, greaterThanOrEqualTo(const Duration(seconds: 30)));
        expect(espera, lessThanOrEqualTo(const Duration(seconds: 33)));
      }
    });

    test('na volta do sinal espera de 0 a 120 s', () {
      for (var i = 0; i < 100; i++) {
        expect(
          politica.naVoltaDoSinal(),
          lessThanOrEqualTo(const Duration(seconds: 120)),
        );
      }
    });
  });
}
