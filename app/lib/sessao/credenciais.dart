import 'dart:convert';

import '../api/cliente_api.dart';

/// O par de tokens da sessão do app e a conta dona dele, como a API devolve
/// na confirmação do código e na renovação (especificação da sessão,
/// seção 7).
///
/// Os tokens nunca vão para o log: o [toString] não mostra nenhum.
class Credenciais {
  const Credenciais({
    required this.tokenDeAcesso,
    required this.acessoVenceEm,
    required this.tokenDeRenovacao,
    required this.renovacaoVenceEm,
    required this.contaId,
    required this.cadastroCompleto,
  });

  /// Vai em todo pedido (`Authorization: Bearer rdl_at_...`). Vale 1 hora.
  final String tokenDeAcesso;
  final DateTime acessoVenceEm;

  /// Só serve para pedir um par novo em `POST /v1/sessions/refresh`.
  final String tokenDeRenovacao;
  final DateTime renovacaoVenceEm;

  final String contaId;

  /// Se a conta já passou pelo cadastro (`profile_complete`).
  final bool cadastroCompleto;

  /// As mesmas credenciais, com o cadastro feito.
  Credenciais comCadastroCompleto() => Credenciais(
    tokenDeAcesso: tokenDeAcesso,
    acessoVenceEm: acessoVenceEm,
    tokenDeRenovacao: tokenDeRenovacao,
    renovacaoVenceEm: renovacaoVenceEm,
    contaId: contaId,
    cadastroCompleto: true,
  );

  /// Lê a resposta da API. Devolve `null` se faltar algum campo ou vier
  /// errado.
  static Credenciais? ler(Json corpo) {
    final acesso = corpo['access_token'];
    final acessoVence = _data(corpo['access_expires_at']);
    final renovacao = corpo['refresh_token'];
    final renovacaoVence = _data(corpo['refresh_expires_at']);
    final conta = corpo['account'];
    if (acesso is! String ||
        acesso.isEmpty ||
        acessoVence == null ||
        renovacao is! String ||
        renovacao.isEmpty ||
        renovacaoVence == null ||
        conta is! Json) {
      return null;
    }
    final id = conta['id'];
    final completo = conta['profile_complete'];
    if (id is! String || id.isEmpty || completo is! bool) return null;
    return Credenciais(
      tokenDeAcesso: acesso,
      acessoVenceEm: acessoVence,
      tokenDeRenovacao: renovacao,
      renovacaoVenceEm: renovacaoVence,
      contaId: id,
      cadastroCompleto: completo,
    );
  }

  /// Lê o texto gravado no cofre por [paraGuardar]. Devolve `null` se não
  /// dá para ler.
  static Credenciais? lerGuardadas(String texto) {
    try {
      final corpo = jsonDecode(texto);
      return corpo is Json ? ler(corpo) : null;
    } on FormatException {
      return null;
    }
  }

  /// Texto para gravar no cofre, no mesmo formato da resposta da API. Vai
  /// numa chave só, assim o par novo nunca fica gravado pela metade.
  String paraGuardar() => jsonEncode({
    'access_token': tokenDeAcesso,
    'access_expires_at': acessoVenceEm.toUtc().toIso8601String(),
    'refresh_token': tokenDeRenovacao,
    'refresh_expires_at': renovacaoVenceEm.toUtc().toIso8601String(),
    'account': {'id': contaId, 'profile_complete': cadastroCompleto},
  });

  static DateTime? _data(Object? valor) =>
      valor is String ? DateTime.tryParse(valor) : null;

  @override
  String toString() =>
      'Credenciais(conta $contaId, cadastro completo: $cadastroCompleto)';
}
