import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';
import 'rotas.dart';

/// Moldura das telas da caminhada: conteúdo da aba em cima e a barra de
/// abas embaixo, com o botão SOS no meio.
class CascaComAbas extends StatelessWidget {
  const CascaComAbas({super.key, required this.casca});

  final StatefulNavigationShell casca;

  void _irParaAba(int indice) {
    // Tocar de novo na aba ativa volta para o começo dela.
    casca.goBranch(indice, initialLocation: indice == casca.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: casca,
      bottomNavigationBar: BarraDeAbas(
        indiceAtual: casca.currentIndex,
        aoEscolherAba: _irParaAba,
        aoTocarSos: () => context.push(Rotas.sos),
      ),
    );
  }
}

class _Aba {
  const _Aba(this.rotulo, this.icone, this.iconeAtivo);
  final String rotulo;
  final IconData icone;
  final IconData iconeAtivo;
}

const _abas = [
  _Aba('Caminho', Icons.signpost_outlined, Icons.signpost),
  _Aba('Mapa', Icons.map_outlined, Icons.map),
  _Aba('Carimbos', Icons.approval_outlined, Icons.approval),
  _Aba('Perfil', Icons.person_outline, Icons.person),
];

/// Barra de abas do design: Caminho, Mapa, SOS, Carimbos, Perfil.
class BarraDeAbas extends StatelessWidget {
  const BarraDeAbas({
    super.key,
    required this.indiceAtual,
    required this.aoEscolherAba,
    required this.aoTocarSos,
  });

  final int indiceAtual;
  final ValueChanged<int> aoEscolherAba;
  final VoidCallback aoTocarSos;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    Widget aba(int i) => Expanded(
      child: _ItemAba(
        key: ValueKey('aba-${_abas[i].rotulo}'),
        aba: _abas[i],
        ativa: i == indiceAtual,
        aoTocar: () => aoEscolherAba(i),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.superficie,
        border: Border(
          top: BorderSide(color: p.borda, width: MedidasRota.borda),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: MedidasRota.espacoP),
          child: Row(
            children: [
              aba(0),
              aba(1),
              // Row em vez de Center: Center ocuparia a altura toda da tela.
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [BotaoSos(aoTocar: aoTocarSos)],
                ),
              ),
              aba(2),
              aba(3),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemAba extends StatelessWidget {
  const _ItemAba({
    super.key,
    required this.aba,
    required this.ativa,
    required this.aoTocar,
  });

  final _Aba aba;
  final bool ativa;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    // Na aba ativa o ícone fica numa pílula amarela, então o ícone usa a
    // cor de texto sobre o destaque (preto) também na Noite.
    final corIcone = ativa ? p.textoSobreDestaque : p.texto;

    return Semantics(
      button: true,
      selected: ativa,
      label: 'Aba ${aba.rotulo}',
      excludeSemantics: true,
      child: InkWell(
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(MedidasRota.raioBotao),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: MedidasRota.alvoMinimo),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 56,
                height: 32,
                decoration: BoxDecoration(
                  color: ativa ? p.destaque : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  border: ativa
                      ? Border.all(color: CoresRota.tinta, width: 2)
                      : null,
                ),
                child: Icon(
                  ativa ? aba.iconeAtivo : aba.icone,
                  color: corIcone,
                  size: 26,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                aba.rotulo,
                maxLines: 1,
                overflow: TextOverflow.visible,
                softWrap: false,
                style: tema.textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botão SOS redondo e vermelho. Vermelho é reservado para o SOS.
class BotaoSos extends StatelessWidget {
  const BotaoSos({super.key, required this.aoTocar});

  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final contorno = Theme.of(context).brightness == Brightness.light
        ? CoresRota.tinta
        : CoresRota.branco;

    return Semantics(
      button: true,
      label: 'SOS, pedir socorro',
      excludeSemantics: true,
      child: Material(
        color: p.sos,
        shape: CircleBorder(
          side: BorderSide(color: contorno, width: MedidasRota.borda),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: SizedBox.square(
            dimension: MedidasRota.botaoSos,
            child: Center(
              child: Text(
                'SOS',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(color: p.textoSobreSos),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
