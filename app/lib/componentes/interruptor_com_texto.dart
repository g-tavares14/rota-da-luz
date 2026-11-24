import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Liga/desliga grande com "Sim" ou "Não" escrito dentro, para o estado
/// não depender só da cor nem da posição da bolinha.
class InterruptorComTexto extends StatelessWidget {
  const InterruptorComTexto({
    super.key,
    required this.valor,
    required this.aoMudar,
    required this.rotulo,
  });

  final bool valor;
  final ValueChanged<bool> aoMudar;

  /// Lido pelo leitor de tela, ex.: "Economia de bateria".
  final String rotulo;

  static const _largura = 80.0;
  static const _altura = 44.0;
  static const _bolinha = 32.0;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final texto = valor ? 'Sim' : 'Não';
    final corTexto = valor ? p.fundo : p.texto;

    return Semantics(
      container: true,
      toggled: valor,
      label: rotulo,
      value: texto,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => aoMudar(!valor),
        borderRadius: BorderRadius.circular(_altura),
        child: SizedBox(
          height: MedidasRota.alvoMinimo,
          width: _largura,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: _largura,
              height: _altura,
              decoration: BoxDecoration(
                color: valor ? p.texto : p.superficie,
                borderRadius: BorderRadius.circular(_altura),
                border: Border.all(color: p.texto, width: MedidasRota.borda),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: valor
                        ? const Alignment(-0.7, 0)
                        : const Alignment(0.7, 0),
                    child: Text(
                      texto,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: corTexto),
                    ),
                  ),
                  AnimatedAlign(
                    duration: const Duration(milliseconds: 150),
                    alignment: valor
                        ? const Alignment(0.85, 0)
                        : const Alignment(-0.85, 0),
                    child: Container(
                      width: _bolinha,
                      height: _bolinha,
                      decoration: BoxDecoration(
                        color: valor ? p.destaque : p.texto,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
