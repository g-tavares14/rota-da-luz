import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/cabecalho_de_etapa.dart';
import '../../componentes/caixa_de_aviso.dart';
import '../../componentes/campo_de_texto.dart';
import '../../componentes/formatadores.dart';
import '../../componentes/layout_de_formulario.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// "Entre com seu celular": a mesma tela serve para quem está chegando e
/// para quem já tem conta. Não tem senha; o código chega por SMS (ou e-mail).
class TelaEntrar extends StatefulWidget {
  const TelaEntrar({super.key});

  @override
  State<TelaEntrar> createState() => _TelaEntrarState();
}

class _TelaEntrarState extends State<TelaEntrar> {
  final _formulario = GlobalKey<FormState>();
  final _celular = TextEditingController();
  final _email = TextEditingController();
  bool _usarEmail = false;

  @override
  void dispose() {
    _celular.dispose();
    _email.dispose();
    super.dispose();
  }

  String? _validarCelular(String? valor) {
    final texto = valor ?? '';
    if (contarDigitos(texto) == 0) {
      return 'Digite o número do seu celular com o DDD.';
    }
    if (!celularCompleto(texto)) {
      return 'Confira o número: o DDD e mais 9 números, começando com 9.';
    }
    return null;
  }

  String? _validarEmail(String? valor) {
    final email = (valor ?? '').trim();
    if (email.isEmpty) return 'Digite o seu e-mail.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Confira o e-mail, ex.: nome@email.com';
    }
    return null;
  }

  void _receberCodigo() {
    if (!(_formulario.currentState?.validate() ?? false)) return;
    // Provisório: nada é enviado ainda; a tela do código só mostra para
    // onde ele iria.
    context.push(
      _usarEmail
          ? Rotas.codigoPara(_email.text.trim(), porEmail: true)
          : Rotas.codigoPara(_celular.text),
    );
  }

  void _trocarModo() {
    setState(() => _usarEmail = !_usarEmail);
    _formulario.currentState?.reset();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formulario,
      child: LayoutDeFormulario(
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
              validador: _validarEmail,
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
                    validador: _validarCelular,
                    aoEnviar: (_) => _receberCodigo(),
                  ),
                ),
              ],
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
            onPressed: _receberCodigo,
            child: Text(
              _usarEmail
                  ? 'Receber código por e-mail'
                  : 'Receber código por SMS',
            ),
          ),
          const SizedBox(height: MedidasRota.espacoP),
          TextButton(
            onPressed: _trocarModo,
            child: Text(
              _usarEmail ? 'Prefiro usar celular' : 'Prefiro usar e-mail',
            ),
          ),
          const SizedBox(height: MedidasRota.espacoP),
          const _AvisoDeTermos(),
        ],
      ),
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
