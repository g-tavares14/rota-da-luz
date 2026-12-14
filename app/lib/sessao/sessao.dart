import 'package:flutter/foundation.dart';

import '../modelos/perfil.dart';
import 'cofre.dart';
import 'credenciais.dart';

/// A sessão do app neste celular: se há alguém dentro, com quais tokens, e
/// a cópia do perfil.
///
/// Guarda as [Credenciais] e o [Perfil] no [Cofre] e avisa os ouvintes (o
/// roteador) quando a sessão abre, renova, termina ou o cadastro é salvo.
class Sessao extends ChangeNotifier {
  Sessao({required this._cofre, this._credenciais, this._perfil});

  /// Chave das [Credenciais] no [Cofre].
  static const chaveNoCofre = 'sessao';

  /// Chave da cópia do [Perfil] no [Cofre].
  static const chaveDoPerfil = 'perfil';

  final Cofre _cofre;
  Credenciais? _credenciais;
  Perfil? _perfil;
  bool _terminouPelaApi = false;

  /// Identifica esta entrada no aparelho, mesmo ao reentrar na mesma conta.
  /// A renovação de tokens não muda a geração.
  int _geracao = 0;
  int get geracao => _geracao;

  // Serializa só as mutações do cofre, nunca a espera pela rede. Uma operação
  // que aguardou atrás de outra entrada ou saída não altera a nova sessão.
  Future<void> _escrita = Future.value();
  Future<void> _alterar(
    Future<void> Function() gravar, {
    bool entrada = false,
  }) {
    final atual = _geracao;
    return _escrita = _escrita.then((_) async {
      if (entrada || atual == _geracao) await gravar();
    });
  }

  /// Lê a sessão e o perfil que ficaram guardados no celular. Sem nada
  /// guardado, ou se o cofre não abre, a sessão começa fechada.
  static Future<Sessao> carregar(Cofre cofre) async {
    Credenciais? guardadas;
    Perfil? perfil;
    try {
      final texto = await cofre.ler(chaveNoCofre);
      if (texto != null) guardadas = Credenciais.lerGuardadas(texto);
      final textoDoPerfil = await cofre.ler(chaveDoPerfil);
      if (textoDoPerfil != null) perfil = Perfil.lerGuardado(textoDoPerfil);
      if (perfil != null && perfil.paraGuardar() != textoDoPerfil) {
        // Cópia de uma versão antiga, com o CPF inteiro (antes da decisão
        // 0021): grava de novo só com o que o app guarda hoje.
        await cofre.gravar(chaveDoPerfil, perfil.paraGuardar());
      }
    } on Exception catch (erro) {
      // Pode acontecer no Android quando a chave do Keystore se perde. Sem os
      // tokens, a pessoa entra de novo com o código.
      debugPrint('Sessão guardada não pôde ser lida: ${erro.runtimeType}');
    }
    return Sessao(cofre: cofre, credenciais: guardadas, perfil: perfil);
  }

  /// A cópia do perfil, ou `null` se este celular não tem nenhuma. Fica
  /// quando a API termina a sessão, para o SOS ter o contato.
  Perfil? get perfil => _perfil;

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
  Future<void> abrir(Credenciais credenciais) => _alterar(() async {
    if (_perfil case final perfil? when perfil.contaId != credenciais.contaId) {
      // Outra conta entrou neste celular: a cópia da anterior sai.
      await _apagar(chaveDoPerfil);
      _perfil = null;
    }
    await _gravar(credenciais);
    _credenciais = credenciais;
    _terminouPelaApi = false;
    _geracao++;
    notifyListeners();
  }, entrada: true);

  /// Troca o par pelo que a renovação devolveu. Grava antes de alguém usar o
  /// token de acesso novo (seção 3.4 da especificação da sessão): se o app
  /// fechar no meio, o cofre já tem o par novo.
  Future<void> renovar(Credenciais novas) => _alterar(() async {
    if (novas.contaId != _credenciais?.contaId) return;
    await _gravar(novas);
    _credenciais = novas;
    notifyListeners();
  });

  /// A API disse que a sessão acabou: apaga os tokens. Só uma resposta da
  /// API chega aqui, nunca a falta de internet (decisão 0013).
  Future<void> terminarPelaApi() => _alterar(() async {
    await _apagar(chaveNoCofre);
    _credenciais = null;
    _terminouPelaApi = true;
    _geracao++;
    notifyListeners();
  });

  /// Guarda a cópia do perfil que a API devolveu e marca o cadastro como
  /// feito.
  Future<void> guardarPerfil(Perfil perfil) => _alterar(() async {
    if (perfil.contaId != _credenciais?.contaId) return;
    try {
      await _cofre.gravar(chaveDoPerfil, perfil.paraGuardar());
    } on Exception catch (erro) {
      // A API já tem o perfil; sem a cópia, o Perfil mostra menos coisas.
      debugPrint('Perfil não pôde ser gravado: ${erro.runtimeType}');
    }
    _perfil = perfil;
    final credenciais = _credenciais;
    if (credenciais != null && !credenciais.cadastroCompleto) {
      await _gravar(credenciais.comCadastroCompleto());
      _credenciais = credenciais.comCadastroCompleto();
    }
    notifyListeners();
  });

  /// "Sair deste celular": apaga os tokens e a cópia do perfil. O pacote
  /// offline e as preferências ficam.
  Future<void> sair() => _alterar(() async {
    await _apagar(chaveNoCofre);
    await _apagar(chaveDoPerfil);
    _credenciais = null;
    _perfil = null;
    _terminouPelaApi = false;
    _geracao++;
    notifyListeners();
  });

  Future<void> _apagar(String chave) async {
    try {
      await _cofre.apagar(chave);
    } on Exception catch (erro) {
      debugPrint('Cofre não pôde apagar "$chave": ${erro.runtimeType}');
    }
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
