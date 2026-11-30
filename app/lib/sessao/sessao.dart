import 'package:flutter/foundation.dart';

import 'cofre.dart';
import 'credenciais.dart';

/// A sessão do app neste celular: se há alguém dentro e com quais tokens.
///
/// Guarda as [Credenciais] no [Cofre] e avisa os ouvintes (o roteador)
/// quando a sessão abre, renova ou termina.
class Sessao extends ChangeNotifier {
  Sessao({required this._cofre, this._credenciais});

  /// Chave das [Credenciais] no [Cofre].
  static const chaveNoCofre = 'sessao';

  final Cofre _cofre;
  Credenciais? _credenciais;
  bool _terminouPelaApi = false;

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

  /// Se a API disse que a sessão acabou (`401` na renovação). A tela Entrar
  /// avisa a pessoa até ela entrar de novo.
  bool get terminouPelaApi => _terminouPelaApi;

  /// Abre a sessão com o par que a API devolveu na confirmação do código.
  /// Grava no cofre antes de avisar, para o par não se perder se o app
  /// fechar logo depois.
  Future<void> abrir(Credenciais credenciais) async {
    await _gravar(credenciais);
    _credenciais = credenciais;
    _terminouPelaApi = false;
    notifyListeners();
  }

  /// Troca o par pelo que a renovação devolveu. Grava antes de alguém usar o
  /// token de acesso novo (seção 3.4 da especificação da sessão): se o app
  /// fechar no meio, o cofre já tem o par novo.
  Future<void> renovar(Credenciais novas) async {
    await _gravar(novas);
    _credenciais = novas;
    notifyListeners();
  }

  /// A API disse que a sessão acabou: apaga os tokens. Só uma resposta da
  /// API chega aqui, nunca a falta de internet (decisão 0013).
  Future<void> terminarPelaApi() async {
    try {
      await _cofre.apagar(chaveNoCofre);
    } on Exception catch (erro) {
      debugPrint('Sessão não pôde ser apagada: ${erro.runtimeType}');
    }
    _credenciais = null;
    _terminouPelaApi = true;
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
