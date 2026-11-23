import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Tela de marcação para as partes do app que ainda vão ser feitas.
///
/// Cada tela real substitui esta na sua própria entrega.
class TelaProvisoria extends StatelessWidget {
  const TelaProvisoria({
    super.key,
    required this.titulo,
    required this.descricao,
    this.icone,
    this.mostrarVoltar = false,
    this.acoes = const [],
  });

  final String titulo;
  final String descricao;
  final IconData? icone;
  final bool mostrarVoltar;
  final List<Widget> acoes;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);

    return Scaffold(
      appBar: mostrarVoltar ? AppBar() : null,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(MedidasRota.margemTela),
          children: [
            if (icone != null) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Icon(icone, size: 48),
              ),
              const SizedBox(height: MedidasRota.espacoM),
            ],
            Text(titulo, style: tema.textTheme.headlineLarge),
            const SizedBox(height: MedidasRota.espacoP),
            Text(descricao, style: tema.textTheme.bodyLarge),
            const SizedBox(height: MedidasRota.espacoG),
            Align(
              alignment: Alignment.centerLeft,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.superficie,
                  borderRadius: BorderRadius.circular(MedidasRota.raioCampo),
                  border: Border.all(color: p.borda, width: MedidasRota.borda),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MedidasRota.espacoM,
                    vertical: MedidasRota.espacoP,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.construction, size: 22),
                      const SizedBox(width: MedidasRota.espacoP),
                      Text('Em construção', style: tema.textTheme.titleSmall),
                    ],
                  ),
                ),
              ),
            ),
            if (acoes.isNotEmpty) ...[
              const SizedBox(height: MedidasRota.espacoGG),
              for (final acao in acoes) ...[
                acao,
                const SizedBox(height: MedidasRota.espacoM),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
