import 'package:flutter/services.dart';

final _digito = RegExp(r'\d');

bool _ehDigito(String c) => _digito.hasMatch(c);

String _soDigitos(String texto) => texto.replaceAll(RegExp(r'\D'), '');

/// Quantos dígitos tem o texto, ignorando pontuação e espaços.
int contarDigitos(String texto) => _soDigitos(texto).length;

/// Telefone brasileiro completo com DDD: celular (9 + 8 números) ou fixo
/// (8 números que não começam com 9).
bool telefoneCompleto(String texto) {
  final d = _soDigitos(texto);
  if (d.length < 3) return false;
  final celular = d[2] == '9';
  return d.length == (celular ? 11 : 10);
}

/// Os 67 DDDs válidos da Anatel (seção 2.1 da especificação da verificação).
const _dddsValidos = {
  '11',
  '12',
  '13',
  '14',
  '15',
  '16',
  '17',
  '18',
  '19',
  '21',
  '22',
  '24',
  '27',
  '28',
  '31',
  '32',
  '33',
  '34',
  '35',
  '37',
  '38',
  '41',
  '42',
  '43',
  '44',
  '45',
  '46',
  '47',
  '48',
  '49',
  '51',
  '53',
  '54',
  '55',
  '61',
  '62',
  '63',
  '64',
  '65',
  '66',
  '67',
  '68',
  '69',
  '71',
  '73',
  '74',
  '75',
  '77',
  '79',
  '81',
  '82',
  '83',
  '84',
  '85',
  '86',
  '87',
  '88',
  '89',
  '91',
  '92',
  '93',
  '94',
  '95',
  '96',
  '97',
  '98',
  '99',
};

/// Se os 2 primeiros dígitos são um DDD brasileiro da lista da Anatel.
bool dddValido(String texto) {
  final d = _soDigitos(texto);
  return d.length >= 2 && _dddsValidos.contains(d.substring(0, 2));
}

/// Celular brasileiro completo com DDD (para receber SMS).
bool celularCompleto(String texto) {
  final d = _soDigitos(texto);
  return d.length == 11 && d[2] == '9';
}

/// Põe o cursor depois do mesmo número de dígitos que ele tinha antes da
/// formatação, para quem edita no meio do texto não ser jogado para o fim.
TextEditingValue _comCursorNoLugar(TextEditingValue novo, String formatado) {
  final cursor = novo.selection.isValid
      ? novo.selection.baseOffset.clamp(0, novo.text.length)
      : novo.text.length;
  final digitosAntes = _soDigitos(novo.text.substring(0, cursor)).length;
  var posicao = 0;
  var vistos = 0;
  while (posicao < formatado.length && vistos < digitosAntes) {
    if (_ehDigito(formatado[posicao])) vistos++;
    posicao++;
  }
  return TextEditingValue(
    text: formatado,
    selection: TextSelection.collapsed(offset: posicao),
  );
}

/// Celular ou fixo brasileiro com DDD: "(12) 99123-4567" ou "(12) 3123-4567".
class FormatadorTelefone extends TextInputFormatter {
  const FormatadorTelefone();

  /// Formata um texto qualquer (só os dígitos contam, no máximo 11).
  static String formatar(String texto) {
    var d = _soDigitos(texto);
    if (d.length > 11) d = d.substring(0, 11);
    if (d.isEmpty) return '';
    if (d.length <= 2) return '($d';
    final ddd = d.substring(0, 2);
    final resto = d.substring(2);
    // Celular começa com 9 e tem 5 + 4 números; fixo tem 4 + 4.
    final corte = resto.startsWith('9') ? 5 : 4;
    if (resto.length <= corte) return '($ddd) $resto';
    return '($ddd) ${resto.substring(0, corte)}-${resto.substring(corte)}';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => _comCursorNoLugar(newValue, formatar(newValue.text));
}

/// CPF no formato "123.456.789-09". Só números, no máximo 11.
class FormatadorCpf extends TextInputFormatter {
  const FormatadorCpf();

  static String formatar(String texto) {
    var d = _soDigitos(texto);
    if (d.length > 11) d = d.substring(0, 11);
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 3 || i == 6) b.write('.');
      if (i == 9) b.write('-');
      b.write(d[i]);
    }
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => _comCursorNoLugar(newValue, formatar(newValue.text));
}

/// Se os 11 números do CPF passam na conta dos dígitos verificadores da
/// Receita Federal (módulo 11). Os 11 números iguais passam na conta, mas
/// não existem, e são recusados (seção 2 da especificação do cadastro).
bool cpfValido(String texto) {
  final d = _soDigitos(texto);
  if (d.length != 11) return false;
  if (d.split('').every((c) => c == d[0])) return false;
  return d[9] == _digitoDoCpf(d.substring(0, 9)) &&
      d[10] == _digitoDoCpf(d.substring(0, 10));
}

/// O dígito verificador que vem depois de [numeros]: o último número tem
/// peso 2, o anterior 3, e assim por diante.
String _digitoDoCpf(String numeros) {
  var soma = 0;
  for (var i = 0; i < numeros.length; i++) {
    soma += int.parse(numeros[i]) * (numeros.length + 1 - i);
  }
  final resto = soma % 11;
  return resto < 2 ? '0' : '${11 - resto}';
}
