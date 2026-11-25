import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';
import 'desenho_do_mapa.dart';
import 'painel_do_mapa.dart';

/// Aviso de que o peregrino saiu da rota, sobre o mapa, com a volta até a
/// bifurcação.
///
/// Só visual: quando a geofence entrar, o app abre esta tela sozinho ao
/// sair do caminho. A distância e a orientação são as do design.
class TelaForaDaRota extends StatefulWidget {
  const TelaForaDaRota({super.key});

  @override
  State<TelaForaDaRota> createState() => _TelaForaDaRotaState();
}

class _TelaForaDaRotaState extends State<TelaForaDaRota> {
  /// Depois de "Mostrar a volta" o aviso sai da frente e fica só o mapa com
  /// o caminho de volta e o painel embaixo.
  var _mostrandoVolta = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: DesenhoDoMapa(foraDaRota: true)),
          if (!_mostrandoVolta)
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  MedidasRota.espacoM,
                  MedidasRota.espacoG,
                  MedidasRota.espacoM,
                  0,
                ),
                child: _AvisoForaDaRota(
                  aoMostrarAVolta: () => setState(() => _mostrandoVolta = true),
                  aoDesviarDeProposito: () => context.go(Rotas.mapa),
                ),
              ),
            ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: PainelDoMapa(
              rotulo: 'VOLTE',
              distancia: '230 m',
              tempo: '≈ 3 min a pé',
              complemento: 'depois siga a linha azul',
            ),
          ),
        ],
      ),
    );
  }
}

class _AvisoForaDaRota extends StatelessWidget {
  const _AvisoForaDaRota({
    required this.aoMostrarAVolta,
    required this.aoDesviarDeProposito,
  });

  final VoidCallback aoMostrarAVolta;
  final VoidCallback aoDesviarDeProposito;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final noite = tema.brightness == Brightness.dark;
    final cor = noite ? p.texto : CoresRota.tinta;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(MedidasRota.espacoM + 2),
        decoration: BoxDecoration(
          color: p.fundoAlerta,
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao + 4),
          border: Border.all(
            color: noite ? p.alerta : CoresRota.tinta,
            width: MedidasRota.borda,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 40,
                  color: noite ? p.alerta : CoresRota.tinta,
                ),
                const SizedBox(width: MedidasRota.espacoP + 4),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Você saiu da rota',
                      style: tema.textTheme.headlineLarge?.copyWith(
                        color: cor,
                        fontSize: 28,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoP),
            Text(
              'Está a 230 m do caminho. Volte pela estrada de terra até a '
              'bifurcação.',
              style: tema.textTheme.titleMedium?.copyWith(
                color: cor,
                fontWeight: TipografiaRota.semiNegrito,
                height: 1.35,
              ),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            FilledButton(
              onPressed: aoMostrarAVolta,
              style: noite
                  ? null
                  : FilledButton.styleFrom(
                      backgroundColor: CoresRota.tinta,
                      foregroundColor: CoresRota.branco,
                    ),
              child: const Text('Mostrar a volta'),
            ),
            const SizedBox(height: MedidasRota.espacoP + 4),
            OutlinedButton(
              onPressed: aoDesviarDeProposito,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(
                  double.infinity,
                  MedidasRota.alvoMinimo,
                ),
                textStyle: tema.textTheme.titleMedium,
              ),
              child: const Text('Estou desviando de propósito'),
            ),
          ],
        ),
      ),
    );
  }
}
