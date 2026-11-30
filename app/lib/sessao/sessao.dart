import 'package:flutter/foundation.dart';

import 'cofre.dart';
import 'credenciais.dart';

/// A sessão do app neste celular: se há alguém dentro e com quais tokens.
///
/// Guarda as [Credenciais] no [Cofre] e avisa os ouvintes (o roteador)
/// quando a sessão abre ou fecha.
class Sessao extends ChangeNotifier {
  Sessao({required this._cofre, this._credenciais});

  /// Chave das [Credenciais] no [Cofre].
  static const chaveNoCofre = 'sessao';

  final Cofre _cofre;
  Credenciais? _credenciais;

  /// Lê a sessão que ficou guardada no celular. Sem nada guardado, ou se o
  /// cofre não abre, a sessão começa fechada.
  static Future<Sessao> carregar(Cofre cofre) async {
    Credenciais? guardadas;
    try {
      final texto = await cofre.ler(chaveNoCofre);
      if (texto != null) guardadas = Credenciais.lerGuardadas(texto);
    } on Exception catch (erro) {
      // Pode acontecer no Android quando a chave do Keystore se perde. Sem os
      // tokens, a pessoa entra de novo com o código.
      debugPrint('Sessão guardada não pôde ser lida: ${erro.runtimeType}');
    }
    return Sessao(cofre: cofre, credenciais: guardadas);
  }

  /// Os tokens e a conta, ou `null` se ninguém entrou neste celular.
  Credenciais? get credenciais => _credenciais;

  bool get aberta => _credenciais != null;

  /// Se quem está dentro já passou pelo cadastro.
  bool get cadastroCompleto => _credenciais?.cadastroCompleto ?? false;

  /// Abre a sessão com o par que a API devolveu na confirmação do código.
  /// Grava no cofre antes de avisar, para o par não se perder se o app
  /// fechar logo depois.
  Future<void> abrir(Credenciais credenciais) async {
    await _gravar(credenciais);
    _credenciais = credenciais;
    notifyListeners();
  }

  Future<void> _gravar(Credenciais credenciais) async {
    try {
      await _cofre.gravar(chaveNoCofre, credenciais.paraGuardar());
    } on Exception catch (erro) {
      // Sem o cofre, a sessão vale só até o app fechar: melhor do que
      // perder o código que a pessoa acabou de confirmar.
      debugPrint('Sessão não pôde ser gravada: ${erro.runtimeType}');
    }
  }
}
