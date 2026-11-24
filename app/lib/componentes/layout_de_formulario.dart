import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Estrutura das telas de formulário: cabeçalho, título, conteúdo que rola
/// e o botão principal preso embaixo.
class LayoutDeFormulario extends StatelessWidget {
  const LayoutDeFormulario({
    super.key,
    required this.cabecalho,
    required this.titulo,
    this.subtitulo,
    this.subtituloRico,
    this.abaixoDoSubtitulo,
    required this.conteudo,
    required this.rodape,
  });

  final Widget cabecalho;
  final String titulo;
  final String? subtitulo;

  /// No lugar de [subtitulo] quando parte do texto vai em negrito,
  /// ex.: o número para onde o código foi enviado.
  final InlineSpan? subtituloRico;

  /// Logo abaixo do subtítulo, sem o espaço que vem antes do conteúdo,
  /// ex.: o link "Trocar número".
  final Widget? abaixoDoSubtitulo;
  final List<Widget> conteudo;

  /// Botões no fim da tela (ficam fixos enquanto o conteúdo rola).
  final List<Widget> rodape;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final subtitulo = subtituloRico ?? _textoOuNulo(this.subtitulo);

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  MedidasRota.margemTela,
                  MedidasRota.espacoG,
                  MedidasRota.margemTela,
                  MedidasRota.espacoG,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cabecalho,
                    const SizedBox(height: MedidasRota.espacoG),
                    Semantics(
                      header: true,
                      child: Text(titulo, style: tema.textTheme.headlineLarge),
                    ),
                    if (subtitulo != null) ...[
                      const SizedBox(height: MedidasRota.espacoP),
                      Text.rich(subtitulo, style: tema.textTheme.bodyLarge),
                    ],
                    ?abaixoDoSubtitulo,
                    const SizedBox(height: MedidasRota.espacoG),
                    ...conteudo,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.margemTela,
                MedidasRota.espacoP,
                MedidasRota.margemTela,
                MedidasRota.espacoM,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rodape,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static InlineSpan? _textoOuNulo(String? texto) =>
      texto == null ? null : TextSpan(text: texto);
}
