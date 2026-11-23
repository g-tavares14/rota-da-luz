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

/// CPF no formato "123.456.789-09". Se a pessoa digitar letras (passaporte),
/// o texto fica como está, só em maiúsculas.
class FormatadorCpfOuPassaporte extends TextInputFormatter {
  const FormatadorCpfOuPassaporte();

  static bool _ehPassaporte(String texto) =>
      RegExp(r'[^0-9.\-\s]').hasMatch(texto);

  static String formatar(String texto) {
    if (_ehPassaporte(texto)) return texto.toUpperCase();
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
  ) {
    if (_ehPassaporte(newValue.text)) {
      return newValue.copyWith(text: newValue.text.toUpperCase());
    }
    return _comCursorNoLugar(newValue, formatar(newValue.text));
  }
}
