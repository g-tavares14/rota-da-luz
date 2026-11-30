import '../../componentes/formatadores.dart';

// Regras dos campos do cadastro, as mesmas da API e com as mesmas mensagens
// (seções 1 e 7 da especificação do cadastro). O app confere antes para a
// pessoa não esperar a rede para ver um erro; quem decide é a API.

/// Tamanhos dos nomes, em caracteres.
const maximoDoNome = 100;
const minimoDoContato = 2;
const maximoDoContato = 60;

final _letra = RegExp(r'\p{L}', unicode: true);

/// Tudo o que não pode estar num nome: só letras de qualquer alfabeto (com
/// os acentos escritos separados, `\p{M}`), espaço, hífen, apóstrofo (reto
/// ou o curvo do iPhone) e ponto.
final _foraDoNome = RegExp(r"[^\p{L}\p{M} \-'’.]", unicode: true);

/// Números e caracteres invisíveis (de controle, ou espaços que não são o
/// espaço comum).
final _foraDoContato = RegExp(r'[\p{N}\p{C}\p{Z}]', unicode: true);

/// Tira os espaços das pontas e troca os repetidos por um, como a API.
String juntarEspacos(String texto) =>
    texto.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).join(' ');

int _tamanho(String texto) => texto.runes.length;

String? conferirNomeCompleto(String texto) {
  final nome = juntarEspacos(texto);
  const incompleto = 'Escreva o nome completo, como vai sair no certificado.';
  if (nome.isEmpty) return incompleto;
  if (_tamanho(nome) > maximoDoNome || _foraDoNome.hasMatch(nome)) {
    return 'Use só letras no nome, até $maximoDoNome.';
  }
  // Um hífen ou ponto solto não é sobrenome.
  final palavras = nome.split(' ').where(_letra.hasMatch).length;
  return palavras < 2 ? incompleto : null;
}

String? conferirCpf(String texto) {
  final semPontuacao = texto.replaceAll(RegExp(r'[.\- ]'), '');
  if (semPontuacao.isEmpty) return 'Digite o seu CPF.';
  if (!RegExp(r'^\d{11}$').hasMatch(semPontuacao)) {
    return 'O CPF tem 11 números.';
  }
  if (!cpfValido(semPontuacao)) {
    return 'Esse CPF não existe. Confira os números.';
  }
  return null;
}

String? conferirNomeDoContato(String texto) {
  final nome = juntarEspacos(texto);
  if (nome.isEmpty) return 'Diga quem avisar numa emergência.';
  final tamanho = _tamanho(nome);
  if (tamanho < minimoDoContato ||
      tamanho > maximoDoContato ||
      _foraDoContato.hasMatch(nome.replaceAll(' ', ''))) {
    return 'Escreva o nome e o parentesco, sem números, até '
        '$maximoDoContato letras.';
  }
  return null;
}

/// O celular do contato. Que ele não é o da própria conta, só a API
/// confere: o app não guarda o celular da conta.
String? conferirCelularDoContato(String texto) {
  if (contarDigitos(texto) == 0) {
    return 'Digite o celular do contato com o DDD.';
  }
  if (!celularCompleto(texto)) {
    return 'Confira o número: o DDD e mais 9 números, começando com 9.';
  }
  if (!dddValido(texto)) {
    return 'Esse DDD não existe. Confira os 2 primeiros números.';
  }
  return null;
}
