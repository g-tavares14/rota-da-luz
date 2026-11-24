import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Cartão de uma permissão do celular: ícone amarelo, nome, para que serve
/// e, à direita, o botão "Permitir" ou o selo "✓ Ativa".
class CartaoDePermissao extends StatelessWidget {
  const CartaoDePermissao({
    super.key,
    required this.icone,
    required this.titulo,
    required this.explicacao,
    required this.permitida,
    required this.aoPermitir,
  });

  final IconData icone;
  final String titulo;

  /// Para que o app usa a permissão, em uma frase.
  final String explicacao;
  final bool permitida;
  final VoidCallback aoPermitir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
        border: Border.all(color: p.borda, width: MedidasRota.borda),
      ),
      child: Padding(
        padding: const EdgeInsets.all(MedidasRota.espacoM),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _IconeAmarelo(icone),
                const SizedBox(width: MedidasRota.espacoM - 4),
                Expanded(
                  child: Text(titulo, style: tema.textTheme.titleMedium),
                ),
                const SizedBox(width: MedidasRota.espacoP),
                if (permitida)
                  _SeloAtiva(titulo: titulo)
                else
                  _BotaoPermitir(titulo: titulo, aoTocar: aoPermitir),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoP + 4),
            Text(
              explicacao,
              style: tema.textTheme.bodyMedium?.copyWith(fontSize: 17),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconeAmarelo extends StatelessWidget {
  const _IconeAmarelo(this.icone);

  final IconData icone;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    return ExcludeSemantics(
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: p.destaque,
          borderRadius: BorderRadius.circular(10),
          // O quadrado amarelo tem sempre contorno escuro, também na Noite.
          border: Border.all(color: CoresRota.tinta, width: MedidasRota.borda),
        ),
        child: Icon(icone, color: p.textoSobreDestaque, size: 26),
      ),
    );
  }
}

const _larguraDoBotao = 106.0;
const _alturaDoBotao = 52.0;

class _BotaoPermitir extends StatelessWidget {
  const _BotaoPermitir({required this.titulo, required this.aoTocar});

  final String titulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Permitir $titulo',
      excludeSemantics: true,
      child: FilledButton(
        onPressed: aoTocar,
        style: FilledButton.styleFrom(
          minimumSize: const Size(_larguraDoBotao, _alturaDoBotao),
          padding: const EdgeInsets.symmetric(horizontal: MedidasRota.espacoM),
          textStyle: Theme.of(context).textTheme.titleMedium,
        ),
        child: const Text('Permitir'),
      ),
    );
  }
}

/// "✓ Ativa": não é botão, só mostra que a permissão já foi dada.
class _SeloAtiva extends StatelessWidget {
  const _SeloAtiva({required this.titulo});

  final String titulo;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    return Semantics(
      label: '$titulo: ativa',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(
          minWidth: _larguraDoBotao,
          minHeight: _alturaDoBotao,
        ),
        padding: const EdgeInsets.symmetric(horizontal: MedidasRota.espacoM),
        decoration: BoxDecoration(
          color: p.superficie,
          borderRadius: BorderRadius.circular(MedidasRota.raioBotao),
          border: Border.all(color: p.borda, width: MedidasRota.borda),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check, size: 24),
            const SizedBox(width: MedidasRota.espacoP),
            Text('Ativa', style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}
