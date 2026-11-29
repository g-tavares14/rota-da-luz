import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/api/endereco_da_api.dart';

void main() {
  group('Sem API_URL', () {
    test('o emulador Android usa o 10.0.2.2 do computador', () {
      final endereco = enderecoDaApi(
        definido: '',
        publicado: false,
        plataforma: TargetPlatform.android,
      );
      expect(endereco.toString(), 'http://10.0.2.2:8080');
    });

    test('o simulador do iPhone usa o localhost', () {
      final endereco = enderecoDaApi(
        definido: '',
        publicado: false,
        plataforma: TargetPlatform.iOS,
      );
      expect(endereco.toString(), 'http://localhost:8080');
    });

    test('o app publicado não tem endereço padrão', () {
      expect(
        () => enderecoDaApi(definido: '', publicado: true),
        throwsStateError,
      );
    });
  });

  group('Com API_URL', () {
    test('usa o endereço definido', () {
      for (final publicado in [false, true]) {
        final endereco = enderecoDaApi(
          definido: 'https://api.exemplo.com.br',
          publicado: publicado,
        );
        expect(endereco.toString(), 'https://api.exemplo.com.br');
      }
    });

    test('HTTP só vale fora do app publicado', () {
      const local = 'http://192.168.0.10:8080';
      expect(
        enderecoDaApi(definido: local, publicado: false).toString(),
        local,
      );
      expect(
        () => enderecoDaApi(definido: local, publicado: true),
        throwsStateError,
      );
    });

    for (final (nome, definido) in [
      ('sem o https://', 'api.exemplo.com.br'),
      ('sem o servidor', 'https://'),
      ('outro protocolo', 'ftp://api.exemplo.com.br'),
      ('porta que não é número', 'https://api.exemplo.com.br:abc'),
      ('usuário e senha', 'https://ana:segredo@api.exemplo.com.br'),
      ('parâmetros', 'https://api.exemplo.com.br?x=1'),
      ('fragmento', 'https://api.exemplo.com.br#x'),
    ]) {
      test('recusa $nome', () {
        expect(
          () => enderecoDaApi(definido: definido, publicado: false),
          throwsStateError,
        );
      });
    }

    test('o erro não mostra a senha de um endereço com senha', () {
      for (final definido in [
        'https://ana:segredo@api.exemplo.com.br',
        'ana:segredo@api.exemplo.com.br',
      ]) {
        expect(
          () => enderecoDaApi(definido: definido, publicado: false),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'mensagem',
              isNot(contains('segredo')),
            ),
          ),
        );
      }
    });
  });
}
