import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/distancia.dart';
import '../../componentes/icone_de_ponto.dart';
import '../../componentes/pilula.dart';
import '../../modelos/previa_da_caminhada.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';
import '../mapa/desenho_do_mapa.dart';
import '../mapa/painel_do_mapa.dart';

/// Aba Mapa: o mapa offline da etapa, quanto falta e os filtros de pontos.
///
/// Só visual: o mapa é um desenho de exemplo até entrar o mapa offline de
/// verdade (PMTiles + GPX) e o GPS.
class TelaMapa extends StatefulWidget {
  const TelaMapa({super.key, required this.momento});
  final MomentoDaCaminhada momento;

  @override
  State<TelaMapa> createState() => _TelaMapaState();
}

class _TelaMapaState extends State<TelaMapa> {
  var _agua = true;
  var _comida = true;
  var _pouso = false;

  void _avisarEmBreve(String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    final momento = widget.momento;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              // Só no app de teste: segurar o mapa simula sair da rota. No
              // app de verdade a geofence abre esse aviso sozinha.
              onLongPress: kDebugMode
                  ? () => context.go(Rotas.foraDaRota)
                  : null,
              child: DesenhoDoMapa(mostrarAgua: _agua, mostrarComida: _comida),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.espacoM,
                MedidasRota.espacoG,
                MedidasRota.espacoM,
                0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Pilula(
                        icone: Icons.check,
                        texto: 'Mapa offline · Etapa ${momento.etapa.numero}',
                        rotuloSemantico:
                            'Mapa da etapa ${momento.etapa.numero} salvo no '
                            'celular, funciona sem internet',
                      ),
                    ),
                  ),
                  const SizedBox(width: MedidasRota.espacoP + 4),
                  BotaoDoMapa(
                    icone: Icons.layers_outlined,
                    rotulo: 'Camadas do mapa',
                    aoTocar: () => _avisarEmBreve(
                      'As camadas do mapa chegam numa próxima entrega.',
                    ),
                  ),
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    0,
                    0,
                    MedidasRota.espacoM,
                    MedidasRota.espacoM,
                  ),
                  child: BotaoDoMapa(
                    icone: Icons.near_me_outlined,
                    rotulo: 'Centralizar em mim',
                    aoTocar: () => _avisarEmBreve(
                      'O mapa segue a sua posição quando o GPS entrar.',
                    ),
                  ),
                ),
                PainelDoMapa(
                  rotulo: 'FALTAM',
                  distancia: formatarKm(momento.faltaKm),
                  tempo: momento.tempoEstimado,
                  complemento: 'até ${momento.proximoPonto}',
                  rodape: Wrap(
                    spacing: MedidasRota.espacoP,
                    runSpacing: MedidasRota.espacoP,
                    children: [
                      FiltroDoMapa(
                        icone: iconeDoPonto(TipoDePonto.agua),
                        rotulo: 'Água',
                        ligado: _agua,
                        aoTocar: () => setState(() => _agua = !_agua),
                      ),
                      FiltroDoMapa(
                        icone: iconeDoPonto(TipoDePonto.comida),
                        rotulo: 'Comida',
                        ligado: _comida,
                        aoTocar: () => setState(() => _comida = !_comida),
                      ),
                      FiltroDoMapa(
                        icone: iconeDoPonto(TipoDePonto.pouso),
                        rotulo: 'Pouso',
                        ligado: _pouso,
                        aoTocar: () => setState(() => _pouso = !_pouso),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
