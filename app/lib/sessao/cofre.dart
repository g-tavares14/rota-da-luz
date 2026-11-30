import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Lugar protegido do celular para guardar textos pequenos: os tokens da
/// sessão e, depois, o CPF (especificação da sessão, seção 3.3).
abstract interface class Cofre {
  /// O valor guardado em [chave], ou `null` se não há nada.
  Future<String?> ler(String chave);

  /// Grava [valor] em [chave], trocando o que havia.
  Future<void> gravar(String chave, String valor);

  /// Apaga o que há em [chave]. Não reclama se não há nada.
  Future<void> apagar(String chave);
}

/// O [Cofre] do celular: Keychain no iOS e, no Android, cifrado com uma chave
/// do Keystore (`flutter_secure_storage`). Nunca o `shared_preferences`.
class CofreSeguro implements Cofre {
  CofreSeguro([FlutterSecureStorage? armazenamento])
    : _armazenamento =
          armazenamento ??
          const FlutterSecureStorage(
            // O app lê os tokens em segundo plano depois do primeiro desbloqueio
            // (posição, fila de carimbos), e o backup do iCloud não leva os
            // tokens para outro aparelho.
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _armazenamento;

  @override
  Future<String?> ler(String chave) => _armazenamento.read(key: chave);

  @override
  Future<void> gravar(String chave, String valor) =>
      _armazenamento.write(key: chave, value: valor);

  @override
  Future<void> apagar(String chave) => _armazenamento.delete(key: chave);
}

/// [Cofre] que esquece tudo quando o app fecha. Serve para os testes e para
/// montar o app sem o celular por trás.
class CofreNaMemoria implements Cofre {
  CofreNaMemoria([Map<String, String>? inicial]) : valores = {...?inicial};

  /// O que está guardado, para os testes conferirem.
  final Map<String, String> valores;

  @override
  Future<String?> ler(String chave) async => valores[chave];

  @override
  Future<void> gravar(String chave, String valor) async =>
      valores[chave] = valor;

  @override
  Future<void> apagar(String chave) async => valores.remove(chave);
}
