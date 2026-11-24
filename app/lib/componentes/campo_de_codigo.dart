import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Código de verificação em caixinhas, uma por número, como no design.
///
/// Por baixo é um campo de texto só (invisível, por cima das caixas), assim
/// funcionam o preenchimento automático do SMS, colar o código inteiro e
/// apagar com o teclado. A caixa da vez fica amarela; com erro, todas
/// ganham o anel laranja e a mensagem aparece embaixo com um ícone.
class CampoDeCodigo extends StatefulWidget {
  const CampoDeCodigo({
    super.key,
    required this.controlador,
    this.tamanho = 6,
    this.erro,
    this.rotuloAcessivel = 'Código de verificação',
    this.autofocus = true,
    this.aoMudar,
    this.aoEnviar,
  });

  final TextEditingController controlador;

  /// Quantos números tem o código.
  final int tamanho;

  /// Mensagem de erro. Quando não é nula, as caixas ficam com anel laranja.
  final String? erro;
  final String rotuloAcessivel;
  final bool autofocus;
  final ValueChanged<String>? aoMudar;

  /// Tecla "concluído" do teclado.
  final ValueChanged<String>? aoEnviar;

  @override
  State<CampoDeCodigo> createState() => _CampoDeCodigoState();
}

class _CampoDeCodigoState extends State<CampoDeCodigo> {
  final _foco = FocusNode(debugLabel: 'campo-de-codigo');

  @override
  void initState() {
    super.initState();
    _foco.addListener(_redesenhar);
    widget.controlador.addListener(_aoMudarTexto);
  }

  @override
  void didUpdateWidget(CampoDeCodigo antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.controlador != widget.controlador) {
      antigo.controlador.removeListener(_aoMudarTexto);
      widget.controlador.addListener(_aoMudarTexto);
    }
  }

  @override
  void dispose() {
    widget.controlador.removeListener(_aoMudarTexto);
    _foco.dispose();
    super.dispose();
  }

  void _redesenhar() => setState(() {});

  /// O cursor fica sempre no fim: as caixas mostram o código da esquerda
  /// para a direita, então digitar no meio confundiria.
  void _aoMudarTexto() {
    final c = widget.controlador;
    final fim = TextSelection.collapsed(offset: c.text.length);
    if (c.selection.isCollapsed && c.selection != fim) {
      c.selection = fim;
      return;
    }
    _redesenhar();
  }

  @override
  Widget build(BuildContext context) {
    final codigo = widget.controlador.text;
    final erro = widget.erro;
    // A caixa da vez: a próxima vazia, ou a última quando já está completo.
    final atual = _foco.hasFocus
        ? codigo.length.clamp(0, widget.tamanho - 1)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, limites) {
                  const espaco = 10.0;
                  final largura =
                      (limites.maxWidth - espaco * (widget.tamanho - 1)) /
                      widget.tamanho;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var i = 0; i < widget.tamanho; i++)
                        CaixaDeDigito(
                          key: ValueKey('caixa-codigo-$i'),
                          digito: i < codigo.length ? codigo[i] : null,
                          atual: i == atual,
                          comErro: erro != null,
                          largura: largura,
                        ),
                    ],
                  );
                },
              ),
            ),
            // O campo de verdade, transparente, por cima das caixas: tocar
            // em qualquer caixa abre o teclado.
            Positioned.fill(
              child: Semantics(
                label: widget.rotuloAcessivel,
                hint: 'Digite os ${widget.tamanho} números',
                child: Theme(
                  data: Theme.of(context).copyWith(
                    textSelectionTheme: const TextSelectionThemeData(
                      selectionColor: Colors.transparent,
                      cursorColor: Colors.transparent,
                    ),
                  ),
                  child: TextField(
                    key: const ValueKey('campo-codigo'),
                    controller: widget.controlador,
                    focusNode: _foco,
                    autofocus: widget.autofocus,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(widget.tamanho),
                    ],
                    showCursor: false,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(color: Colors.transparent),
                    // Sem borda nem fundo: quem desenha são as caixas.
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      constraints: BoxConstraints.expand(),
                    ),
                    onChanged: widget.aoMudar,
                    onSubmitted: widget.aoEnviar,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (erro != null) ...[
          // Um pouco mais que o normal por causa do anel em volta das caixas.
          const SizedBox(height: MedidasRota.espacoM + 4),
          MensagemDeErro(erro),
        ],
      ],
    );
  }
}

/// Uma caixinha do código.
class CaixaDeDigito extends StatelessWidget {
  const CaixaDeDigito({
    super.key,
    required this.digito,
    required this.atual,
    required this.comErro,
    required this.largura,
    this.altura = 64,
  });

  final String? digito;

  /// A caixa onde o próximo número entra: fica amarela.
  final bool atual;

  /// Anel laranja por fora da borda (vermelho é só do SOS).
  final bool comErro;
  final double largura;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final digito = this.digito;
    return Container(
      width: largura,
      height: altura,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: atual ? p.destaque : p.superficie,
        borderRadius: BorderRadius.circular(MedidasRota.raioCampo),
        border: Border.all(color: p.borda, width: MedidasRota.borda),
        boxShadow: comErro
            ? [BoxShadow(color: p.alerta, spreadRadius: 4)]
            : null,
      ),
      child: digito == null
          ? null
          : Text(
              digito,
              style: TipografiaRota.mono.copyWith(
                fontSize: 30,
                letterSpacing: 0,
                color: atual ? p.textoSobreDestaque : p.texto,
              ),
            ),
    );
  }
}

/// Mensagem de erro com ícone (cor nunca sozinha), lida pelo leitor de tela
/// assim que aparece.
class MensagemDeErro extends StatelessWidget {
  const MensagemDeErro(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final estilo = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: PaletaRota.of(context).texto,
      fontWeight: TipografiaRota.negrito,
    );
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.error_outline, size: 26, color: estilo?.color),
            ),
          ),
          const SizedBox(width: MedidasRota.espacoP + 4),
          Expanded(child: Text(texto, style: estilo)),
        ],
      ),
    );
  }
}
