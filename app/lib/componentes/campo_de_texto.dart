import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Rótulo em negrito acima de um ou mais campos.
class RotuloDeCampo extends StatelessWidget {
  const RotuloDeCampo(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MedidasRota.espacoP),
      child: Text(texto, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

/// Campo de texto no padrão do app: texto grande, borda de 3 dp, anel
/// amarelo no foco e anel laranja quando tem erro.
class CampoDeTexto extends StatelessWidget {
  const CampoDeTexto({
    super.key,
    required this.controlador,
    required this.rotuloAcessivel,
    this.dica,
    this.teclado,
    this.formatadores,
    this.preenchimentoAutomatico,
    this.acaoDoTeclado = TextInputAction.next,
    this.maiusculas = TextCapitalization.none,
    this.validador,
    this.erro,
    this.somenteLeitura = false,
    this.mono = false,
    this.aoMudar,
    this.aoEnviar,
  });

  final TextEditingController controlador;

  /// O que o leitor de tela fala (o rótulo visível fica fora do campo).
  final String rotuloAcessivel;
  final String? dica;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formatadores;
  final Iterable<String>? preenchimentoAutomatico;
  final TextInputAction acaoDoTeclado;
  final TextCapitalization maiusculas;
  final FormFieldValidator<String>? validador;

  /// Mensagem de erro mostrada embaixo do campo (com o anel laranja).
  final String? erro;

  /// Não deixa mudar o texto, mas mantém o foco: o teclado volta sozinho
  /// quando o campo é liberado (ex.: depois de um erro da API).
  final bool somenteLeitura;

  /// Usa a fonte Mono (documentos e códigos).
  final bool mono;
  final ValueChanged<String>? aoMudar;
  final ValueChanged<String>? aoEnviar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final estiloBase = mono
        ? TipografiaRota.mono.copyWith(color: PaletaRota.of(context).texto)
        : tema.textTheme.titleLarge?.copyWith(
            fontWeight: TipografiaRota.semiNegrito,
          );

    return Semantics(
      label: rotuloAcessivel,
      child: TextFormField(
        controller: controlador,
        readOnly: somenteLeitura,
        style: estiloBase,
        keyboardType: teclado,
        inputFormatters: formatadores,
        autofillHints: preenchimentoAutomatico,
        textInputAction: acaoDoTeclado,
        textCapitalization: maiusculas,
        validator: validador,
        forceErrorText: erro,
        onChanged: aoMudar,
        onFieldSubmitted: aoEnviar,
        decoration: InputDecoration(hintText: dica, errorMaxLines: 3),
      ),
    );
  }
}
