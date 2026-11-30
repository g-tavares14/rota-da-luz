import 'dart:convert';

import '../api/cliente_api.dart';

/// Como o peregrino vai fazer a rota (`travel_mode`).
enum ModoDeViagem {
  aPe('walk', 'A pé'),
  deBike('bike', 'De bike');

  const ModoDeViagem(this.valorNaApi, this.rotulo);

  final String valorNaApi;

  /// Como aparece na tela: "A pé" ou "De bike".
  final String rotulo;

  static ModoDeViagem? ler(Object? valor) => switch (valor) {
    'walk' => aPe,
    'bike' => deBike,
    _ => null,
  };
}

/// O que a tela de cadastro manda em `PUT /v1/me/profile`, como a pessoa
/// digitou. Quem limpa e confere de novo é a API.
class DadosDoCadastro {
  const DadosDoCadastro({
    required this.nomeCompleto,
    required this.cpf,
    required this.contatoNome,
    required this.contatoCelular,
    required this.modo,
  });

  final String nomeCompleto;
  final String cpf;
  final String contatoNome;
  final String contatoCelular;
  final ModoDeViagem modo;

  Json paraApi() => {
    'full_name': nomeCompleto,
    'cpf': cpf,
    'emergency_contact': {'name': contatoNome, 'phone': contatoCelular},
    'travel_mode': modo.valorNaApi,
  };

  @override
  String toString() => 'DadosDoCadastro(${modo.valorNaApi})';
}

/// O perfil do peregrino como a API devolveu (`profile`), com a conta dona
/// dele. O app guarda uma cópia para mostrar o Perfil sem internet e para o
/// SOS ter o contato (seção 4.4 da especificação do cadastro).
///
/// Tem CPF e celulares: o [toString] não mostra nenhum dado da pessoa.
class Perfil {
  const Perfil({
    required this.contaId,
    required this.nomeCompleto,
    required this.cpf,
    required this.cpfMascarado,
    required this.contatoNome,
    required this.contatoCelular,
    required this.modo,
  });

  final String contaId;
  final String nomeCompleto;

  /// Os 11 números, sem pontuação.
  final String cpf;

  /// "•••.982.247-••".
  final String cpfMascarado;
  final String contatoNome;

  /// Em E.164: "+5512998765432".
  final String contatoCelular;
  final ModoDeViagem modo;

  /// Lê a resposta de `PUT /v1/me/profile` ou `GET /v1/me`, com `account` e
  /// `profile`. Devolve `null` se faltar algum campo ou vier errado.
  static Perfil? ler(Json corpo) {
    final conta = corpo['account'];
    final perfil = corpo['profile'];
    if (conta is! Json || perfil is! Json) return null;
    final contato = perfil['emergency_contact'];
    if (contato is! Json) return null;
    final contaId = conta['id'];
    final nome = perfil['full_name'];
    final cpf = perfil['cpf'];
    final cpfMascarado = perfil['cpf_masked'];
    final contatoNome = contato['name'];
    final contatoCelular = contato['phone'];
    final modo = ModoDeViagem.ler(perfil['travel_mode']);
    if (contaId is! String ||
        nome is! String ||
        cpf is! String ||
        cpfMascarado is! String ||
        contatoNome is! String ||
        contatoCelular is! String ||
        modo == null) {
      return null;
    }
    return Perfil(
      contaId: contaId,
      nomeCompleto: nome,
      cpf: cpf,
      cpfMascarado: cpfMascarado,
      contatoNome: contatoNome,
      contatoCelular: contatoCelular,
      modo: modo,
    );
  }

  /// Lê o texto gravado por [paraGuardar]. Devolve `null` se não dá para
  /// ler.
  static Perfil? lerGuardado(String texto) {
    try {
      final corpo = jsonDecode(texto);
      return corpo is Json ? ler(corpo) : null;
    } on FormatException {
      return null;
    }
  }

  /// Texto para guardar no celular, no formato da resposta da API.
  String paraGuardar() => jsonEncode({
    'account': {'id': contaId},
    'profile': {
      'full_name': nomeCompleto,
      'cpf': cpf,
      'cpf_masked': cpfMascarado,
      'emergency_contact': {'name': contatoNome, 'phone': contatoCelular},
      'travel_mode': modo.valorNaApi,
    },
  });

  @override
  String toString() => 'Perfil(conta $contaId)';
}
