import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/componentes/formatadores.dart';

TextEditingValue digitar(TextInputFormatter f, String texto, {int? cursor}) =>
    f.formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(
        text: texto,
        selection: TextSelection.collapsed(offset: cursor ?? texto.length),
      ),
    );

void main() {
  group('FormatadorTelefone', () {
    test('formata celular com DDD', () {
      expect(FormatadorTelefone.formatar('12991234567'), '(12) 99123-4567');
    });

    test('formata fixo com DDD', () {
      expect(FormatadorTelefone.formatar('1231234567'), '(12) 3123-4567');
    });

    test('formata enquanto digita', () {
      expect(FormatadorTelefone.formatar('1'), '(1');
      expect(FormatadorTelefone.formatar('129'), '(12) 9');
      expect(FormatadorTelefone.formatar('1299123'), '(12) 99123');
      expect(FormatadorTelefone.formatar(''), '');
    });

    test('corta depois de 11 dígitos', () {
      expect(FormatadorTelefone.formatar('129912345678'), '(12) 99123-4567');
    });

    test('mantém o cursor depois do mesmo dígito ao editar no meio', () {
      // Cursor logo depois do "12" num número já formatado.
      final valor = digitar(
        const FormatadorTelefone(),
        '(12) 3123-4567',
        cursor: 3,
      );
      expect(valor.text, '(12) 3123-4567');
      expect(valor.selection.baseOffset, 3);
    });
  });

  group('FormatadorCpf', () {
    test('formata CPF', () {
      expect(FormatadorCpf.formatar('12345678909'), '123.456.789-09');
      expect(FormatadorCpf.formatar('1234'), '123.4');
      expect(FormatadorCpf.formatar('123456789091234'), '123.456.789-09');
    });

    test('letras não entram (o passaporte saiu do cadastro)', () {
      expect(digitar(const FormatadorCpf(), 'ab12').text, '12');
    });
  });

  test('cpfValido confere os dígitos verificadores', () {
    expect(cpfValido('529.982.247-25'), isTrue);
    expect(cpfValido('52998224725'), isTrue);
    expect(cpfValido('529.982.247-24'), isFalse);
    expect(cpfValido('529.982.247-2'), isFalse);
    // Passam na conta, mas não existem.
    for (var d = 0; d <= 9; d++) {
      expect(cpfValido('$d' * 11), isFalse, reason: '$d' * 11);
    }
  });

  test('telefoneCompleto aceita celular com 9 e fixo com 8 números', () {
    expect(telefoneCompleto('(12) 99123-4567'), isTrue);
    expect(telefoneCompleto('(12) 3123-4567'), isTrue);
    expect(telefoneCompleto('(12) 9123-4567'), isFalse);
    expect(telefoneCompleto('(12) 3123-45678'), isFalse);
  });

  test('celularCompleto só aceita celular', () {
    expect(celularCompleto('12991234567'), isTrue);
    expect(celularCompleto('1231234567'), isFalse);
  });

  test('dddValido aceita os DDDs da Anatel e recusa os inexistentes', () {
    for (final valido in ['11', '12', '21', '48', '61', '79', '85', '99']) {
      expect(dddValido('($valido) 99123-4567'), isTrue, reason: valido);
    }
    for (final invalido in [
      '00',
      '09',
      '10',
      '20',
      '23',
      '25',
      '26',
      '29',
      '30',
      '36',
      '39',
      '40',
      '50',
      '52',
      '56',
      '60',
      '70',
      '72',
      '76',
      '78',
      '80',
      '90',
    ]) {
      expect(dddValido('($invalido) 99123-4567'), isFalse, reason: invalido);
    }
    expect(dddValido('1'), isFalse);
    expect(dddValido(''), isFalse);
  });

  test('contarDigitos ignora pontuação', () {
    expect(contarDigitos('(12) 99123-4567'), 11);
    expect(contarDigitos('123.456.789-09'), 11);
  });
}
