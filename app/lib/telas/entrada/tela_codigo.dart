import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/falha_da_api.dart';
import '../../api/verificacao_api.dart';
import '../../componentes/cabecalho_de_etapa.dart';
import '../../componentes/campo_de_codigo.dart';
import '../../componentes/campo_de_texto.dart';
import '../../componentes/layout_de_formulario.dart';
import '../../componentes/link_de_texto.dart';
import '../../componentes/reenvio_de_codigo.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// O que a tela Entrar passa para a tela do código: o código que a API
/// enviou, quanto esperar para pedir outro e como pedir.
class PedidoDeCodigo {
  const PedidoDeCodigo({
    required this.enviada,
    required this.espera,
    required this.reenviar,
  });

  final VerificacaoEnviada enviada;
  final Duration espera;

  /// Pede outro código para o mesmo destino (`POST /v1/verifications`).
  final Future<VerificacaoEnviada> Function() reenviar;
}

/// Confere o [codigo] da verificação [verificacaoId] na API e abre a sessão.
typedef ConfirmarCodigo = Future<void> Function(
  String verificacaoId,
  String codigo,
);

/// "Digite o código": confere o código de 6 números que chegou por SMS
/// (ou por e-mail).
///
/// "Confirmar" chama [confirmar]; com o código certo a sessão abre e o
/// roteador leva ao cadastro (conta nova) ou ao Caminho. "Reenviar código"
/// chama [reenviar], e o código novo passa a ser o conferido.
///
/// Sem [confirmar] (telas de exemplo, abertas por [Rotas.codigoPara]),
/// qualquer código completo segue para o cadastro sem falar com a API.
class TelaCodigo extends StatefulWidget {
  const TelaCodigo({
    super.key,
    required this.destino,
    this.porEmail = false,
    this.esperaParaReenviar = intervaloDeReenvio,
    this.reenviar,
    this.verificacaoId,
    this.confirmar,
  });

  /// Para onde o código foi, como a API devolveu (`masked_destination`):
  /// "(12) 9****-4567" ou "a***@email.com".
  final String destino;
  final bool porEmail;
  final Duration esperaParaReenviar;

  /// Pede outro código na API. Sem ele (telas de exemplo), o reenvio só
  /// recomeça a contagem.
  final Future<VerificacaoEnviada> Function()? reenviar;

  /// A verificação do código que foi enviado (`id` da API).
  final String? verificacaoId;

  final ConfirmarCodigo? confirmar;

  static const tamanhoDoCodigo = 6;

  @override
  State<TelaCodigo> createState() => _TelaCodigoState();
}

class _TelaCodigoState extends State<TelaCodigo> {
  final _codigo = TextEditingController();
  String? _erro;

  /// Espera do relógio de reenvio. Cada [_rodadaDoReenvio] nova recomeça a
  /// contagem com ela.
  late Duration _espera = widget.esperaParaReenviar;
  int _rodadaDoReenvio = 0;
  bool _reenviando = false;

  /// A verificação conferida em "Confirmar". Muda a cada reenvio: o código
  /// anterior deixa de valer.
  late String? _verificacaoId = widget.verificacaoId;
  bool _confirmando = false;

  /// Erros da confirmação em que o código não serve mais: a tela limpa as
  /// caixas e libera o "Reenviar código" na hora (seção 6 da especificação
  /// da verificação).
  static const _pedemOutroCodigo = {
    'code_expired',
    'code_blocked',
    'code_used',
    'verification_not_found',
  };

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  String get _meio => widget.porEmail ? 'e-mail' : 'SMS';

  Future<void> _confirmar() async {
    if (_confirmando) return;
    final digitos = _codigo.text.length;
    setState(() {
      _erro = switch (digitos) {
        0 => 'Digite o código que chegou por $_meio.',
        < TelaCodigo.tamanhoDoCodigo =>
          'Faltam números: o código tem ${TelaCodigo.tamanhoDoCodigo}.',
        _ => null,
      };
    });
    if (_erro != null) return;

    final confirmar = widget.confirmar;
    final verificacaoId = _verificacaoId;
    if (confirmar == null || verificacaoId == null) {
      // Tela de exemplo, sem API. Troca no lugar desta tela para o "voltar"
      // do cadastro não cair de novo no código.
      context.pushReplacement(Rotas.cadastro);
      return;
    }

    setState(() => _confirmando = true);
    try {
      // Certo: a sessão abre e o roteador tira esta tela da frente.
      await confirmar(verificacaoId, _codigo.text);
    } on FalhaDaApi catch (falha) {
      if (!mounted) return;
      final pedirOutro =
          falha is ErroDaApi && _pedemOutroCodigo.contains(falha.codigo);
      setState(() {
        _erro = falha.mensagem;
        if (pedirOutro) {
          _codigo.clear();
          _espera = Duration.zero;
          _rodadaDoReenvio++;
        }
      });
    } finally {
      if (mounted) setState(() => _confirmando = false);
    }
  }

  void _aoMudar(String _) {
    if (_erro != null) setState(() => _erro = null);
  }

  Future<void> _reenviar() async {
    setState(() => _erro = null);
    final reenviar = widget.reenviar;
    if (reenviar == null) {
      _avisar('Enviamos um novo código para ${widget.destino}.');
      return;
    }
    if (_reenviando) return;
    _reenviando = true;
    try {
      final enviada = await reenviar();
      if (!mounted) return;
      _verificacaoId = enviada.id;
      _recomecarContagem(enviada.esperaParaReenviar());
      _avisar('Enviamos um novo código para ${widget.destino}.');
    } on FalhaDaApi catch (falha) {
      if (!mounted) return;
      // Com `resend_too_soon` a API diz quando dá para pedir de novo; nos
      // outros erros o link volta na hora para tentar de novo.
      final reenviarEm = falha is ErroDaApi ? falha.reenviarEm : null;
      _recomecarContagem(
        reenviarEm == null ? Duration.zero : esperaAte(reenviarEm),
      );
      _avisar(falha.mensagem);
    } finally {
      _reenviando = false;
    }
  }

  void _recomecarContagem(Duration espera) {
    setState(() {
      _espera = espera;
      _rodadaDoReenvio++;
    });
  }

  void _avisar(String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  void _trocarDestino() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Rotas.entrar);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    const n = TelaCodigo.tamanhoDoCodigo;

    return LayoutDeFormulario(
      cabecalho: const CabecalhoDeEtapa(),
      titulo: 'Digite o código',
      subtituloRico: TextSpan(
        children: [
          TextSpan(text: 'Enviamos $n números por $_meio para '),
          TextSpan(
            // Espaço que não quebra: o número fica inteiro numa linha.
            text: widget.destino.replaceAll(' ', '\u00A0'),
            style: const TextStyle(fontWeight: TipografiaRota.extraNegrito),
          ),
          const TextSpan(text: '.'),
        ],
      ),
      abaixoDoSubtitulo: LinkDeTexto(
        key: const ValueKey('trocar-destino'),
        texto: widget.porEmail ? 'Trocar e-mail' : 'Trocar número',
        aoTocar: _trocarDestino,
      ),
      conteudo: [
        const RotuloDeCampo('Código de $n números'),
        CampoDeCodigo(
          controlador: _codigo,
          tamanho: n,
          erro: _erro,
          rotuloAcessivel: 'Código de $n números',
          aoMudar: _aoMudar,
          aoEnviar: (_) => _confirmar(),
        ),
        const SizedBox(height: MedidasRota.espacoM),
        ReenvioDeCodigo(
          key: ValueKey(_rodadaDoReenvio),
          espera: _espera,
          aoReenviar: _reenviar,
        ),
        const SizedBox(height: MedidasRota.espacoP),
        Text(
          widget.porEmail
              ? 'Não chegou? Confira também a caixa de spam.'
              : 'O celular pode preencher o código sozinho quando o SMS '
                    'chegar.',
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: p.textoSecundario),
        ),
      ],
      rodape: [
        FilledButton(
          onPressed: _confirmando ? null : _confirmar,
          child: Text(_confirmando ? 'Confirmando...' : 'Confirmar'),
        ),
      ],
    );
  }
}
