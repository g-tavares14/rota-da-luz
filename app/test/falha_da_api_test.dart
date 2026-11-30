import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/api/falha_da_api.dart';

void main() {
  group('ErroDaApi.ler', () {
    test('lê o error e a message', () {
      final erro = ErroDaApi.ler(422, {
        'error': 'invalid_phone',
        'message': 'Confira o número.',
      })!;
      expect(erro.status, 422);
      expect(erro.codigo, 'invalid_phone');
      expect(erro.mensagem, 'Confira o número.');
      expect(erro.campos, isEmpty);
      expect(erro.reenviarEm, isNull);
      expect(erro.tentarEm, isNull);
      expect(erro.tentativasRestantes, isNull);
    });

    test('lê os extras de cada erro', () {
      final erro = ErroDaApi.ler(422, {
        'error': 'invalid_profile',
        'message': 'Confira os campos marcados.',
        'fields': {
          'cpf': 'Digite o seu CPF.',
          'emergency_contact.phone': 'Use o celular de outra pessoa.',
        },
        'resend_at': '2027-03-10T09:01:00Z',
        'retry_at': '2027-03-10T10:00:00Z',
        'attempts_remaining': 3,
      })!;
      expect(erro.campos, {
        'cpf': 'Digite o seu CPF.',
        'emergency_contact.phone': 'Use o celular de outra pessoa.',
      });
      expect(erro.reenviarEm, DateTime.utc(2027, 3, 10, 9, 1));
      expect(erro.tentarEm, DateTime.utc(2027, 3, 10, 10));
      expect(erro.tentativasRestantes, 3);
      expect(erro.esperarPor, isNull);
    });

    test(
      'lê o cabeçalho Retry-After em segundos e ignora valores inválidos',
      () {
        final sobrecarregada = ErroDaApi.ler(503, {
          'error': 'overloaded',
          'message': 'Muita gente usando agora.',
        }, retryAfter: ' 5 ')!;
        expect(sobrecarregada.esperarPor, const Duration(seconds: 5));
        expect(sobrecarregada.passageira, isTrue);

        for (final invalido in ['', '0', '-3', 'amanhã']) {
          final erro = ErroDaApi.ler(503, {
            'error': 'overloaded',
            'message': 'Muita gente usando agora.',
          }, retryAfter: invalido)!;
          expect(erro.esperarPor, isNull);
        }
      },
    );

    test('um extra errado não esconde a mensagem', () {
      final erro = ErroDaApi.ler(429, {
        'error': 'too_many_codes',
        'message': 'Você pediu muitos códigos.',
        'fields': {'cpf': 1, 'full_name': 'Use só letras.'},
        'resend_at': 'amanhã',
        'retry_at': 42,
        'attempts_remaining': '3',
      })!;
      expect(erro.mensagem, 'Você pediu muitos códigos.');
      expect(erro.campos, {'full_name': 'Use só letras.'});
      expect(erro.reenviarEm, isNull);
      expect(erro.tentarEm, isNull);
      expect(erro.tentativasRestantes, isNull);

      final semCampos = ErroDaApi.ler(422, {
        'error': 'invalid_profile',
        'message': 'Confira os campos marcados.',
        'fields': ['cpf'],
      })!;
      expect(semCampos.campos, isEmpty);
    });

    for (final (nome, status, corpo) in <(String, int, Object?)>[
      ('nulo', 500, null),
      ('texto', 502, 'Bad Gateway'),
      ('lista', 400, ['error', 'message']),
      ('sem error', 400, {'message': 'Oi.'}),
      ('sem message', 400, {'error': 'x'}),
      ('message que não é texto', 400, {'error': 'x', 'message': 1}),
      ('error vazio', 400, {'error': '', 'message': 'Oi.'}),
      ('message vazia', 400, {'error': 'x', 'message': ''}),
      ('status de sucesso', 200, {'error': 'x', 'message': 'Oi.'}),
    ]) {
      test('não é um erro da API: $nome', () {
        expect(ErroDaApi.ler(status, corpo), isNull);
      });
    }
  });

  group('passageira', () {
    ErroDaApi erro(int status) =>
        ErroDaApi(status: status, codigo: 'x', mensagem: 'Oi.');

    test('um erro do servidor passa; os outros são resposta de verdade', () {
      expect(erro(500).passageira, isTrue);
      expect(erro(503).passageira, isTrue);
      // O 401 da renovação é o que tira a pessoa da conta (decisão 0013).
      expect(erro(401).passageira, isFalse);
      expect(erro(422).passageira, isFalse);
      expect(erro(429).passageira, isFalse);
    });

    test('ficar sem resposta sempre passa e tem uma mensagem', () {
      for (final motivo in MotivoSemResposta.values) {
        final falha = SemResposta(motivo);
        expect(falha.passageira, isTrue);
        expect(falha.mensagem, isNotEmpty);
      }
    });
  });

  test('o texto para o log não mostra a mensagem nem os campos', () {
    final FalhaDaApi erro = ErroDaApi.ler(422, {
      'error': 'invalid_profile',
      'message': 'Mensagem da tela.',
      'fields': {'cpf': 'Esse CPF não existe.'},
    })!;
    expect(erro.toString(), 'ErroDaApi(422 invalid_profile)');
    expect(
      const SemResposta(MotivoSemResposta.tempoEsgotado).toString(),
      'SemResposta(tempoEsgotado)',
    );
  });
}
