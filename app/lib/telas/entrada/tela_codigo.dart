import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/cabecalho_de_etapa.dart';
import '../../componentes/campo_de_codigo.dart';
import '../../componentes/campo_de_texto.dart';
import '../../componentes/layout_de_formulario.dart';
import '../../componentes/link_de_texto.dart';
import '../../componentes/reenvio_de_codigo.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// "Digite o código": confere o código de 6 números que chegou por SMS
/// (ou por e-mail).
///
/// Nesta entrega a tela é só visual: nada é enviado de verdade, e qualquer
/// código completo segue para o cadastro.
class TelaCodigo extends StatefulWidget {
  const TelaCodigo({
    super.key,
    required this.destino,
    this.porEmail = false,
    this.esperaParaReenviar = const Duration(seconds: 60),
  });

  /// Para onde o código foi, já formatado: "(12) 99123-4567" ou o e-mail.
  final String destino;
  final bool porEmail;
  final Duration esperaParaReenviar;

  static const tamanhoDoCodigo = 6;

  @override
  State<TelaCodigo> createState() => _TelaCodigoState();
}

class _TelaCodigoState extends State<TelaCodigo> {
  final _codigo = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  String get _meio => widget.porEmail ? 'e-mail' : 'SMS';

  void _confirmar() {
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
    // Provisório: ainda não há servidor para conferir o código. Qualquer
    // código completo segue para o cadastro. Troca no lugar desta tela para
    // o "voltar" do cadastro não cair de novo no código.
    context.pushReplacement(Rotas.cadastro);
  }

  void _aoMudar(String _) {
    if (_erro != null) setState(() => _erro = null);
  }

  void _reenviar() {
    setState(() => _erro = null);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Enviamos um novo código para ${widget.destino}.'),
        ),
      );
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
          espera: widget.esperaParaReenviar,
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
        FilledButton(onPressed: _confirmar, child: const Text('Confirmar')),
      ],
    );
  }
}
