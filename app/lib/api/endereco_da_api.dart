import 'package:flutter/foundation.dart';

/// Endereço da API definido na compilação:
/// `flutter run --dart-define=API_URL=https://api.exemplo.com.br`.
const _apiUrl = String.fromEnvironment('API_URL');

/// Endereço da API, sem caminho de rota.
///
/// Sem `API_URL`, usa a API rodando no computador (`api/README.md`): o
/// emulador Android chega nele por `10.0.2.2` e o simulador do iPhone por
/// `localhost`. Um celular de verdade precisa do `API_URL`.
///
/// O app publicado (release) só aceita um `API_URL` com HTTPS: os tokens e
/// o CPF não podem passar em texto pela rede. Um endereço errado dá
/// [StateError], para aparecer no primeiro teste e não no meio da rota.
Uri enderecoDaApi({
  String definido = _apiUrl,
  bool publicado = kReleaseMode,
  TargetPlatform? plataforma,
}) {
  if (definido.isEmpty) {
    if (publicado) {
      throw StateError('API_URL é obrigatória no app publicado.');
    }
    final computador =
        (plataforma ?? defaultTargetPlatform) == TargetPlatform.android
        ? '10.0.2.2'
        : 'localhost';
    return Uri(scheme: 'http', host: computador, port: 8080);
  }

  final endereco = Uri.tryParse(definido);
  if (endereco == null ||
      endereco.host.isEmpty ||
      !(endereco.isScheme('https') || endereco.isScheme('http'))) {
    throw StateError(
      'API_URL não é um endereço http(s), ex.: https://api.exemplo.com.br',
    );
  }
  if (endereco.userInfo.isNotEmpty ||
      endereco.hasQuery ||
      endereco.hasFragment) {
    throw StateError('API_URL só pode ter o endereço, a porta e o caminho.');
  }
  if (publicado && !endereco.isScheme('https')) {
    throw StateError('O app publicado só fala com a API por HTTPS.');
  }
  return endereco;
}
