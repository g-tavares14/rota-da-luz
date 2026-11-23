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
    required this.conteudo,
    required this.rodape,
  });

  final Widget cabecalho;
  final String titulo;
  final String? subtitulo;
  final List<Widget> conteudo;

  /// Botões no fim da tela (ficam fixos enquanto o conteúdo rola).
  final List<Widget> rodape;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final subtitulo = this.subtitulo;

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
                      Text(subtitulo, style: tema.textTheme.bodyLarge),
                    ],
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
}
