import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'endereco_da_api.dart';
import 'falha_da_api.dart';

/// Objeto JSON que vai para a API ou volta dela.
typedef Json = Map<String, Object?>;

/// Faz os pedidos à API. Tudo o que dá errado na rede ou na resposta vira
/// uma [FalhaDaApi].
///
/// Só cuida de HTTP e JSON: não guarda tokens, não repete pedidos e não
/// escreve no log.
class ClienteApi {
  ClienteApi({
    Uri? endereco,
    http.Client? clienteHttp,
    this.tempoLimite = const Duration(seconds: 20),
  }) : _endereco = endereco ?? enderecoDaApi(),
       _http = clienteHttp ?? http.Client();

  final Uri _endereco;
  final http.Client _http;

  /// Quanto esperar pela resposta inteira, da conexão ao último byte.
  final Duration tempoLimite;

  /// Faz um GET em [caminho], que começa com "/", ex.: "/v1/me". Com
  /// [token], manda o token de acesso (rotas protegidas).
  /// Use [statusEsperado] para rejeitar sucessos parciais antes de substituir
  /// uma cópia offline completa.
  Future<Json> get(String caminho, {String? token, int? statusEsperado}) =>
      _pedir('GET', caminho, token: token, statusEsperado: statusEsperado);

  /// Faz um POST com [corpo] em JSON. Veja [get].
  Future<Json> post(String caminho, {required Json corpo, String? token}) =>
      _pedir('POST', caminho, corpo: corpo, token: token);

  /// Faz um PUT com [corpo] em JSON. Veja [get].
  Future<Json> put(String caminho, {required Json corpo, String? token}) =>
      _pedir('PUT', caminho, corpo: corpo, token: token);

  /// Faz um DELETE. Veja [get].
  Future<Json> delete(String caminho, {String? token}) =>
      _pedir('DELETE', caminho, token: token);

  /// Fecha as conexões. Depois disso, o cliente não faz mais pedidos.
  void fechar() => _http.close();

  Future<Json> _pedir(
    String metodo,
    String caminho, {
    Json? corpo,
    String? token,
    int? statusEsperado,
  }) async {
    final desistir = Completer<void>();
    // A API nunca redireciona. Quem faz isso é a página de login de um
    // Wi-Fi, e o token e os dados não podem ir para lá.
    final pedido =
        http.AbortableRequest(
            metodo,
            _url(caminho),
            abortTrigger: desistir.future,
          )
          ..followRedirects = false
          ..headers[HttpHeaders.acceptHeader] = 'application/json';
    if (token != null) {
      pedido.headers[HttpHeaders.authorizationHeader] = 'Bearer $token';
    }
    if (corpo != null) {
      pedido.headers[HttpHeaders.contentTypeHeader] = 'application/json';
      pedido.bodyBytes = utf8.encode(jsonEncode(corpo));
    }

    final http.Response resposta;
    try {
      resposta = await _enviar(pedido).timeout(
        tempoLimite,
        onTimeout: () {
          // Fecha a conexão em vez de só parar de esperar por ela.
          desistir.complete();
          throw const SemResposta(MotivoSemResposta.tempoEsgotado);
        },
      );
    } on http.ClientException {
      throw const SemResposta(MotivoSemResposta.semConexao);
    } on IOException {
      // O certificado recusado (TlsException) chega aqui.
      throw const SemResposta(MotivoSemResposta.semConexao);
    }
    final dados = _ler(resposta);
    if (statusEsperado != null && resposta.statusCode != statusEsperado) {
      throw const SemResposta(MotivoSemResposta.respostaEstranha);
    }
    return dados;
  }

  Future<http.Response> _enviar(http.BaseRequest pedido) async =>
      http.Response.fromStream(await _http.send(pedido));

  /// Junta o endereço e o caminho. O servidor é sempre o do endereço, para o
  /// token não ir para outro lugar.
  Uri _url(String caminho) {
    assert(caminho.startsWith('/'), 'O caminho começa com "/": $caminho');
    final base = _endereco.path.endsWith('/')
        ? _endereco.path.substring(0, _endereco.path.length - 1)
        : _endereco.path;
    return _endereco.replace(path: '$base$caminho');
  }

  static Json _ler(http.Response resposta) {
    final status = resposta.statusCode;
    if (status == HttpStatus.noContent) return const {};

    final corpo = _decodificar(resposta.bodyBytes);
    if (status >= 200 && status < 300 && corpo is Json) return corpo;
    throw ErroDaApi.ler(
          status,
          corpo,
          retryAfter: resposta.headers[HttpHeaders.retryAfterHeader],
        ) ??
        const SemResposta(MotivoSemResposta.respostaEstranha);
  }

  /// O JSON da resposta, ou `null` se não é JSON em UTF-8.
  static Object? _decodificar(List<int> bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
  }
}
