import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/fila/uuid_v7.dart';

final inicio = DateTime.utc(2027, 3, 10, 9);

void main() {
  group('uuidV7', () {
    final formato = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    test('tem a versão 7 e a variante da RFC', () {
      for (var i = 0; i < 200; i++) {
        expect(uuidV7(), matches(formato));
      }
    });

    test('começa pelo instante em milissegundos', () {
      final id = uuidV7(
        agora: DateTime.fromMillisecondsSinceEpoch(0x0123456789ab),
      );

      expect(id, startsWith('01234567-89ab-7'));
    });

    test('um id criado depois vem depois na ordem do texto', () {
      final antes = uuidV7(agora: inicio);
      final depois = uuidV7(agora: inicio.add(const Duration(milliseconds: 1)));

      expect(antes.compareTo(depois), lessThan(0));
    });
  });
}
