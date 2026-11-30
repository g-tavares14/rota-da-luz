import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/telas/entrada/regras_do_cadastro.dart';

void main() {
  const incompleto = 'Escreva o nome completo, como vai sair no certificado.';
  const soLetras = 'Use só letras no nome, até 100.';

  group('Nome completo', () {
    test('aceita acento, apóstrofo, hífen e ponto', () {
      for (final nome in [
        'Ana Paula Ribeiro',
        'João D’Ávila',
        "Maria d'Ajuda",
        'José Silva-Santos Jr.',
        'Ana  Souza',
        'Lê Văn Thành',
      ]) {
        expect(conferirNomeCompleto(nome), isNull, reason: nome);
      }
    });

    test('vazio ou uma palavra só pede o nome completo', () {
      expect(conferirNomeCompleto(''), incompleto);
      expect(conferirNomeCompleto('   '), incompleto);
      expect(conferirNomeCompleto('Ana'), incompleto);
      // O hífen não é sobrenome.
      expect(conferirNomeCompleto('Ana -'), incompleto);
    });

    test('número, símbolo ou mais de 100 letras', () {
      expect(conferirNomeCompleto('Ana Souza 2'), soLetras);
      expect(conferirNomeCompleto('Ana @Souza'), soLetras);
      expect(conferirNomeCompleto('Ana ${'a' * 97}'), soLetras);
      expect(conferirNomeCompleto('Ana ${'a' * 96}'), isNull);
      // Símbolo e uma palavra só: vale a mensagem do símbolo.
      expect(conferirNomeCompleto('Ana!'), soLetras);
    });

    test('junta os espaços como a API', () {
      expect(juntarEspacos('  Ana   Paula  Ribeiro '), 'Ana Paula Ribeiro');
    });
  });

  group('CPF', () {
    test('aceita com e sem pontuação', () {
      expect(conferirCpf('529.982.247-25'), isNull);
      expect(conferirCpf('52998224725'), isNull);
    });

    test('mensagens da API', () {
      expect(conferirCpf(''), 'Digite o seu CPF.');
      expect(conferirCpf('529.982.247'), 'O CPF tem 11 números.');
      expect(conferirCpf('FX123456789'), 'O CPF tem 11 números.');
      expect(
        conferirCpf('529.982.247-24'),
        'Esse CPF não existe. Confira os números.',
      );
      expect(
        conferirCpf('111.111.111-11'),
        'Esse CPF não existe. Confira os números.',
      );
    });
  });

  group('Contato de emergência', () {
    const nomeErrado =
        'Escreva o nome e o parentesco, sem números, até 60 letras.';

    test('nome', () {
      expect(conferirNomeDoContato('Marcos (irmão)'), isNull);
      expect(conferirNomeDoContato(''), 'Diga quem avisar numa emergência.');
      expect(conferirNomeDoContato('M'), nomeErrado);
      expect(conferirNomeDoContato('Marcos 2'), nomeErrado);
      expect(conferirNomeDoContato('a' * 61), nomeErrado);
      expect(conferirNomeDoContato('Marcos\u0000'), nomeErrado);
    });

    test('celular', () {
      expect(conferirCelularDoContato('(12) 99876-5432'), isNull);
      expect(
        conferirCelularDoContato(''),
        'Digite o celular do contato com o DDD.',
      );
      expect(
        conferirCelularDoContato('(12) 3123-4567'),
        'Confira o número: o DDD e mais 9 números, começando com 9.',
      );
      expect(
        conferirCelularDoContato('(20) 99876-5432'),
        'Esse DDD não existe. Confira os 2 primeiros números.',
      );
    });
  });
}
