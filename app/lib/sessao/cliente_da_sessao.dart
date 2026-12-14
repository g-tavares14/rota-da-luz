import 'dart:async';
import 'dart:typed_data';

import '../api/cliente_api.dart';
import '../api/falha_da_api.dart';
import 'credenciais.dart';
import 'sessao.dart';

/// Quanto antes do fim do token de acesso o app já pede um par novo
/// (seção 3.4 da especificação da sessão).
const folgaDaRenovacao = Duration(minutes: 5);

/// Pedidos às rotas protegidas do app, com o token de acesso da [Sessao].
///
/// Renova o par sozinho (`POST /v1/sessions/refresh`) quando faltam menos de
/// [folgaDaRenovacao] para o acesso vencer, e uma vez quando a API responde
/// `401` num pedido. Só um `401` na renovação termina a sessão: sem
/// internet, tempo esgotado ou `5xx`, os tokens ficam e a falha volta para
/// quem pediu (decisão 0013).
class ClienteDaSessao {
  ClienteDaSessao({
    required this._api,
    required this._sessao,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  final ClienteApi _api;
  final Sessao _sessao;
  final DateTime Function() _agora;

  /// A renovação que está em andamento. Vários pedidos que precisam de um
  /// par novo ao mesmo tempo esperam esta mesma.
  final _renovacoes = <int, Future<Credenciais>>{};

  /// Resposta para quem pede sem ninguém dentro, igual à da API.
  static const semSessao = ErroDaApi(
    status: 401,
    codigo: 'unauthorized',
    mensagem: 'Entre de novo para continuar.',
  );

  /// SOS não espera renovação nem repete uma operação com outra conta.
  Future<Json> sos(String conta, {String? id, Json? corpo}) {
    final atual = _sessao.credenciais;
    if (atual == null ||
        atual.contaId != conta ||
        !atual.acessoVenceEm.isAfter(_agora())) {
      throw semSessao;
    }
    final token = atual.tokenDeAcesso;
    if (id == null) return _api.post('/v1/sos', corpo: corpo!, token: token);
    if (corpo == null) return _api.get('/v1/sos/$id', token: token);
    return _api.put('/v1/sos/$id/position', corpo: corpo, token: token);
  }

  Future<Json> get(String caminho, {int? statusEsperado}) => _comToken(
    (token) => _api.get(caminho, token: token, statusEsperado: statusEsperado),
  );

  Future<Uint8List> pdf(String caminho) =>
      _comToken((token) => _api.pdf(caminho, token: token));

  Future<Json> post(
    String caminho, {
    required Json corpo,
    bool Function()? autorizado,
    Future<bool> Function()? revalidar,
  }) => _comToken(
    (token) => _api.post(caminho, corpo: corpo, token: token),
    autorizado: autorizado,
    revalidar: revalidar,
  );

  Future<Json> put(String caminho, {required Json corpo}) =>
      _comToken((token) => _api.put(caminho, corpo: corpo, token: token));

  Future<Json> delete(String caminho) =>
      _comToken((token) => _api.delete(caminho, token: token));

  /// "Sair deste celular": revoga a sessão na API
  /// (`DELETE /v1/sessions/current`) e apaga os tokens e a cópia do perfil.
  ///
  /// Apaga mesmo se o pedido falhar ou passar de [espera]: sair tem que
  /// funcionar sem internet, e a sessão esquecida vence sozinha em 90 dias
  /// (seção 3.6 da especificação da sessão). Não renova antes: com o token
  /// de acesso vencido, só apaga.
  Future<void> sair({Duration espera = const Duration(seconds: 5)}) async {
    final geracao = _sessao.geracao;
    final credenciais = _sessao.credenciais;
    if (credenciais != null && credenciais.acessoVenceEm.isAfter(_agora())) {
      try {
        await _api
            .delete('/v1/sessions/current', token: credenciais.tokenDeAcesso)
            .timeout(espera);
      } on FalhaDaApi {
        // Sem rede ou sessão já terminada: apagar aqui basta.
      } on TimeoutException {
        // Sinal fraco: a pessoa não espera a API para sair.
      }
    }
    if (_sessao.geracao == geracao) await _sessao.sair();
  }

  Future<T> _comToken<T>(
    Future<T> Function(String token) pedido, {
    bool Function()? autorizado,
    Future<bool> Function()? revalidar,
  }) async {
    final geracao = _sessao.geracao;
    void conferir() {
      if (_sessao.geracao != geracao || autorizado?.call() == false) {
        throw semSessao;
      }
    }

    // Permissões do sistema podem mudar durante o refresh, sem evento de
    // ciclo de vida. A guarda síncrona precisa vir após o último await.
    Future<void> conferirPermissao() async {
      conferir();
      if (!await revalidar!()) throw semSessao;
    }

    conferir();
    final guardadas = _sessao.credenciais;
    if (guardadas == null) throw semSessao;
    var credenciais = guardadas;

    final agora = _agora();
    if (!credenciais.acessoVenceEm.isAfter(agora.add(folgaDaRenovacao))) {
      try {
        credenciais = await _renovar(credenciais, geracao);
      } on FalhaDaApi catch (falha) {
        // Sem rede agora, mas o token ainda vale: o pedido tenta com ele.
        if (!falha.passageira || !credenciais.acessoVenceEm.isAfter(agora)) {
          rethrow;
        }
      }
    }

    if (revalidar != null) await conferirPermissao();
    conferir();
    T resposta;
    try {
      resposta = await pedido(credenciais.tokenDeAcesso);
    } on ErroDaApi catch (erro) {
      if (erro.status != 401) rethrow;
      // O token não vale mais (o relógio do celular pode estar atrasado):
      // renova uma vez e repete. Outro 401 volta para quem pediu.
      conferir();
      final novas = await _renovar(credenciais, geracao);
      if (revalidar != null) await conferirPermissao();
      conferir();
      resposta = await pedido(novas.tokenDeAcesso);
    }
    if (_sessao.geracao != geracao) throw semSessao;
    return resposta;
  }

  /// Um par novo no lugar de [usadas]. Se outro pedido já renovou depois
  /// que este pegou o token, usa o par que ele trouxe.
  Future<Credenciais> _renovar(Credenciais usadas, int geracao) {
    final atuais = _sessao.credenciais;
    if (atuais == null) return Future.error(semSessao);
    if (atuais.tokenDeAcesso != usadas.tokenDeAcesso) {
      return Future.value(atuais);
    }
    return _renovacoes[geracao] ??= _pedirRenovacao(atuais, geracao)
        .whenComplete(() {
          _renovacoes.remove(geracao);
        });
  }

  Future<Credenciais> _pedirRenovacao(Credenciais atuais, int geracao) async {
    final Json resposta;
    try {
      resposta = await _api.post(
        '/v1/sessions/refresh',
        corpo: {'refresh_token': atuais.tokenDeRenovacao},
      );
    } on ErroDaApi catch (erro) {
      // session_expired, session_revoked ou invalid_refresh_token: a API
      // disse que a sessão acabou.
      if (erro.status == 401 && _sessao.geracao == geracao) {
        await _sessao.terminarPelaApi();
      }
      rethrow;
    }
    if (_sessao.geracao != geracao) throw semSessao;
    final novas = Credenciais.ler(resposta);
    if (novas == null || novas.contaId != atuais.contaId) {
      throw const SemResposta(MotivoSemResposta.respostaEstranha);
    }
    await _sessao.renovar(novas);
    return novas;
  }
}
