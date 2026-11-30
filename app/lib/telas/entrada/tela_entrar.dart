import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/falha_da_api.dart';
import '../../api/verificacao_api.dart';
import '../../componentes/aviso_de_alerta.dart';
import '../../componentes/cabecalho_de_etapa.dart';
import '../../componentes/caixa_de_aviso.dart';
import '../../componentes/campo_de_texto.dart';
import '../../componentes/formatadores.dart';
import '../../componentes/layout_de_formulario.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';
import 'tela_codigo.dart';

/// "Entre com seu celular": a mesma tela serve para quem está chegando e
/// para quem já tem conta. Não tem senha; o código chega por SMS (ou e-mail).
class TelaEntrar extends StatefulWidget {
  const TelaEntrar({super.key, required this.verificacao, this.aviso});

  final VerificacaoApi verificacao;

  /// Aviso que a tela já abre mostrando, ex.: "Sua sessão terminou...".
  /// Some quando a pessoa mexe no campo, como os erros da API.
  final String? aviso;

  @override
  State<TelaEntrar> createState() => _TelaEntrarState();
}

class _TelaEntrarState extends State<TelaEntrar> {
  final _celular = TextEditingController();
  final _email = TextEditingController();
  bool _usarEmail = false;
  bool _enviando = false;
  String? _erroDoCampo;
  late String? _erroDaApi = widget.aviso;

  /// O último código pedido, para voltar à tela dele se a pessoa pedir de
  /// novo para o mesmo destino antes de poder reenviar.
  ({CanalDeVerificacao canal, String chave, VerificacaoEnviada enviada})?
  _ultimoPedido;

  @override
  void dispose() {
    _celular.dispose();
    _email.dispose();
    super.dispose();
  }

  String? _validarCelular(String valor) {
    if (contarDigitos(valor) == 0) {
      return 'Digite o número do seu celular com o DDD.';
    }
    if (!celularCompleto(valor)) {
      return 'Confira o número: o DDD e mais 9 números, começando com 9.';
    }
    if (!dddValido(valor)) {
      return 'Este DDD não existe. Confira os 2 primeiros números.';
    }
    return null;
  }

  String? _validarEmail(String valor) {
    final email = valor.trim();
    if (email.isEmpty) return 'Digite o seu e-mail.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Confira o e-mail, ex.: nome@email.com';
    }
    return null;
  }

  static bool _ehErroDoCampo(String codigo) =>
      codigo == 'invalid_phone' ||
      codigo == 'invalid_area_code' ||
      codigo == 'invalid_email';

  void _limparErros(String _) {
    if (_erroDoCampo != null || _erroDaApi != null) {
      setState(() {
        _erroDoCampo = null;
        _erroDaApi = null;
      });
    }
  }

  Future<void> _receberCodigo() async {
    if (_enviando) return;
    final erroLocal = _usarEmail
        ? _validarEmail(_email.text)
        : _validarCelular(_celular.text);
    if (erroLocal != null) {
      setState(() {
        _erroDoCampo = erroLocal;
        _erroDaApi = null;
      });
      return;
    }

    final canal = _usarEmail
        ? CanalDeVerificacao.email
        : CanalDeVerificacao.sms;
    final destino = _usarEmail ? _email.text.trim() : _celular.text;

    setState(() {
      _enviando = true;
      _erroDoCampo = null;
      _erroDaApi = null;
    });

    final VerificacaoEnviada enviada;
    try {
      enviada = await _pedir(canal, destino);
    } on FalhaDaApi catch (falha) {
      if (!mounted) return;
      final ultimo = _ultimoPedido;
      if (falha is ErroDaApi &&
          falha.codigo == 'resend_too_soon' &&
          ultimo != null &&
          ultimo.canal == canal &&
          ultimo.chave == _chaveDoDestino(canal, destino)) {
        // O código pedido há menos de 60 s ainda vale: volta para a tela
        // dele em vez de deixar a pessoa sem como digitá-lo.
        setState(() => _enviando = false);
        final reenviarEm = falha.reenviarEm;
        await _abrirCodigo(
          ultimo.enviada,
          reenviarEm == null
              ? ultimo.enviada.esperaParaReenviar()
              : esperaAte(reenviarEm),
          canal,
          destino,
        );
        return;
      }
      setState(() {
        _enviando = false;
        if (falha is ErroDaApi && _ehErroDoCampo(falha.codigo)) {
          _erroDoCampo = falha.mensagem;
        } else {
          _erroDaApi = falha.mensagem;
        }
      });
      return;
    } catch (_) {
      if (mounted) setState(() => _enviando = false);
      rethrow;
    }

    if (!mounted) return;
    setState(() => _enviando = false);
    await _abrirCodigo(enviada, enviada.esperaParaReenviar(), canal, destino);
  }

  /// Pede o código e guarda o pedido em [_ultimoPedido]. A tela do código
  /// também reenvia por aqui.
  Future<VerificacaoEnviada> _pedir(
    CanalDeVerificacao canal,
    String destino,
  ) async {
    final enviada = await widget.verificacao.pedirCodigo(
      canal: canal,
      destino: destino,
    );
    _ultimoPedido = (
      canal: canal,
      chave: _chaveDoDestino(canal, destino),
      enviada: enviada,
    );
    return enviada;
  }

  Future<void> _abrirCodigo(
    VerificacaoEnviada enviada,
    Duration espera,
    CanalDeVerificacao canal,
    String destino,
  ) => context.push(
    Rotas.codigo,
    extra: PedidoDeCodigo(
      enviada: enviada,
      espera: espera,
      reenviar: () => _pedir(canal, destino),
    ),
  );

  /// O destino sem formatação, para comparar dois pedidos.
  static String _chaveDoDestino(CanalDeVerificacao canal, String destino) =>
      switch (canal) {
        CanalDeVerificacao.sms => destino.replaceAll(RegExp(r'\D'), ''),
        CanalDeVerificacao.email => destino.trim().toLowerCase(),
      };

  void _trocarModo() {
    setState(() {
      _usarEmail = !_usarEmail;
      _erroDoCampo = null;
      _erroDaApi = null;
    });
  }

  String get _textoBotaoPrincipal {
    if (_enviando) return 'Enviando código...';
    return _usarEmail ? 'Receber código por e-mail' : 'Receber código por SMS';
  }

  @override
  Widget build(BuildContext context) {
    final erroDaApi = _erroDaApi;
    return LayoutDeFormulario(
      cabecalho: const CabecalhoDeEtapa(),
      titulo: _usarEmail ? 'Entre com seu e-mail' : 'Entre com seu celular',
      subtitulo: _usarEmail
          ? 'Enviamos um código por e-mail. Não precisa criar senha.'
          : 'Enviamos um código por SMS. Não precisa criar senha.',
      conteudo: [
        if (_usarEmail) ...[
          const RotuloDeCampo('E-mail'),
          CampoDeTexto(
            key: const ValueKey('campo-email'),
            controlador: _email,
            rotuloAcessivel: 'E-mail',
            dica: 'nome@email.com',
            teclado: TextInputType.emailAddress,
            preenchimentoAutomatico: const [AutofillHints.email],
            acaoDoTeclado: TextInputAction.done,
            erro: _erroDoCampo,
            somenteLeitura: _enviando,
            aoMudar: _limparErros,
            aoEnviar: (_) => _receberCodigo(),
          ),
        ] else ...[
          const RotuloDeCampo('Número do celular'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _PrefixoDoPais(),
              const SizedBox(width: MedidasRota.espacoM - 4),
              Expanded(
                child: CampoDeTexto(
                  key: const ValueKey('campo-celular'),
                  controlador: _celular,
                  rotuloAcessivel: 'Número do celular com DDD',
                  dica: '(00) 00000-0000',
                  teclado: TextInputType.phone,
                  formatadores: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d()\s-]')),
                    const FormatadorTelefone(),
                  ],
                  preenchimentoAutomatico: const [
                    AutofillHints.telephoneNumberNational,
                  ],
                  acaoDoTeclado: TextInputAction.done,
                  erro: _erroDoCampo,
                  somenteLeitura: _enviando,
                  aoMudar: _limparErros,
                  aoEnviar: (_) => _receberCodigo(),
                ),
              ),
            ],
          ),
        ],
        if (erroDaApi != null) ...[
          const SizedBox(height: MedidasRota.espacoM),
          Semantics(
            liveRegion: true,
            child: AvisoDeAlerta(
              key: const ValueKey('erro-entrar'),
              texto: erroDaApi,
            ),
          ),
        ],
        const SizedBox(height: MedidasRota.espacoG),
        const CaixaDeAviso(
          icone: Icons.signal_cellular_off,
          destaque: 'Só este passo precisa de internet.',
          texto: 'Depois de entrar, o app funciona sem sinal.',
        ),
      ],
      rodape: [
        FilledButton(
          onPressed: _enviando ? null : _receberCodigo,
          child: Text(_textoBotaoPrincipal),
        ),
        const SizedBox(height: MedidasRota.espacoP),
        TextButton(
          onPressed: _enviando ? null : _trocarModo,
          child: Text(
            _usarEmail ? 'Prefiro usar celular' : 'Prefiro usar e-mail',
          ),
        ),
        const SizedBox(height: MedidasRota.espacoP),
        const _AvisoDeTermos(),
      ],
    );
  }
}

/// Caixa "+55" ao lado do número. Por enquanto só números do Brasil.
class _PrefixoDoPais extends StatelessWidget {
  const _PrefixoDoPais();

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final escuro = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'Código do país: Brasil, mais 55',
      excludeSemantics: true,
      child: Container(
        width: 76,
        height: 61,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: escuro ? p.superficie : CoresRota.papel,
          borderRadius: BorderRadius.circular(MedidasRota.raioCampo),
          border: Border.all(color: p.borda, width: MedidasRota.borda),
        ),
        child: Text('+55', style: Theme.of(context).textTheme.titleLarge),
      ),
    );
  }
}

/// "Ao continuar, você aceita os Termos de uso e a Política de privacidade."
class _AvisoDeTermos extends StatefulWidget {
  const _AvisoDeTermos();

  @override
  State<_AvisoDeTermos> createState() => _AvisoDeTermosState();
}

class _AvisoDeTermosState extends State<_AvisoDeTermos> {
  late final _termos = TapGestureRecognizer()..onTap = _avisarQueFalta;
  late final _privacidade = TapGestureRecognizer()..onTap = _avisarQueFalta;

  // Os textos oficiais ainda vão ser escritos com a associação.
  void _avisarQueFalta() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Este documento ainda está sendo escrito.'),
        ),
      );
  }

  @override
  void dispose() {
    _termos.dispose();
    _privacidade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final estilo = Theme.of(context).textTheme.bodyMedium;
    final link = estilo?.copyWith(
      color: p.link,
      fontWeight: TipografiaRota.extraNegrito,
      decoration: TextDecoration.underline,
      decorationColor: p.link,
    );

    return Text.rich(
      TextSpan(
        style: estilo,
        children: [
          const TextSpan(text: 'Ao continuar, você aceita os '),
          TextSpan(text: 'Termos de uso', style: link, recognizer: _termos),
          const TextSpan(text: ' e a '),
          TextSpan(
            text: 'Política de privacidade (LGPD)',
            style: link,
            recognizer: _privacidade,
          ),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
