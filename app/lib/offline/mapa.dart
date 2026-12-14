import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_map_tiles_pmtiles/vector_map_tiles_pmtiles.dart';
import 'package:vector_tile_renderer/vector_tile_renderer.dart' as vetor;

import '../rota/geometria_da_rota.dart';
import '../tema/tema.dart';
import 'caminhada.dart';

LatLng _coordenada(PontoGeo ponto) => LatLng(ponto.lat, ponto.lon);

vetor.Theme estiloLocal(bool noite) {
  final texto = noite ? '#ffffff' : '#171717';
  final fundo = noite ? '#182328' : '#fff9e5';
  return vetor.ThemeReader().read({
    'version': 8,
    'sources': {
      'rota': {'type': 'vector'},
    },
    'layers': [
      {
        'id': 'fundo',
        'type': 'background',
        'paint': {'background-color': fundo},
      },
      for (final (nome, tipo, cor, largura) in [
        ('landuse', 'fill', noite ? '#254631' : '#c8e2b9', 0),
        ('buildings', 'fill', noite ? '#53595b' : '#dccfbc', 0),
        ('water', 'fill', noite ? '#145e86' : '#8bd5fa', 0),
        ('water', 'line', noite ? '#3983b0' : '#3691bc', 2),
        ('roads', 'line', noite ? '#adaba0' : '#958b78', 2),
      ])
        {
          'id': '$nome-$tipo',
          'type': tipo,
          'source': 'rota',
          'source-layer': nome,
          'paint': {'$tipo-color': cor, if (largura > 0) 'line-width': largura},
        },
      for (final nome in ['roads', 'places'])
        {
          'id': 'nome-$nome',
          'type': 'symbol',
          'source': 'rota',
          'source-layer': nome,
          'layout': {
            'text-field': '{name}',
            'text-size': 14,
            'symbol-placement': nome == 'roads' ? 'line' : 'point',
          },
          'paint': {
            'text-color': texto,
            'text-halo-color': fundo,
            'text-halo-width': 2,
          },
        },
    ],
  });
}

class MapaOffline extends StatefulWidget {
  const MapaOffline({super.key, required this.app});
  final Caminhada app;

  @override
  State<MapaOffline> createState() => _MapaOfflineState();
}

class _MapaOfflineState extends State<MapaOffline> {
  final _controle = MapController();
  late final _pacote = widget.app.pacote!;
  late final _mapa = widget.app.download?.mapaDisponivel;
  late final _linha = _pacote.linha.map(_coordenada).toList();
  PmTilesVectorTileProvider? _tiles;
  bool _falha = false;
  bool _centralizou = false;
  late final _dia = estiloLocal(false);
  late final _noite = estiloLocal(true);

  @override
  void initState() {
    super.initState();
    unawaited(_abrir());
  }

  Future<void> _abrir() async {
    final mapa = _mapa;
    if (mapa == null) return;
    try {
      final provedor = await PmTilesVectorTileProvider.fromSource(
        widget.app.download!.arquivo(mapa).path,
      );
      if (!mounted) {
        await provedor.archive.close();
        return;
      }
      setState(() => _tiles = provedor);
    } on Object {
      if (mounted) setState(() => _falha = true);
    }
  }

  @override
  void dispose() {
    unawaited(_tiles?.archive.close());
    _controle.dispose();
    super.dispose();
  }

  // O pacote tem a chave do mapa (ETag). Dentro da mesma versão,
  // reutilize o traçado e todos os pontos até a paleta mudar. A posição
  // fica por cima, numa camada própria, sem recriar os marcadores fixos.
  late List<Widget> _camadasDaRota;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cores = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;
    _camadasDaRota = [
      PolylineLayer(
        polylines: [
          Polyline(
            points: _linha,
            strokeWidth: 5,
            color: noite ? cores.destaque : cores.link,
            borderStrokeWidth: 2,
            borderColor: cores.fundo,
          ),
        ],
      ),
      MarkerLayer(
        markers: [
          for (final local in _pacote.locais)
            Marker(
              point: _coordenada(local.ponto),
              child: Tooltip(
                message: local.nome,
                child: Icon(
                  local.carimbo ? Icons.approval : Icons.place,
                  color: cores.texto,
                ),
              ),
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cores = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;
    final mapa = _mapa;
    final gps = widget.app.progresso?.gps;
    final centro = gps == null ? _linha.first : _coordenada(gps);
    if (!_centralizou && gps != null) {
      _centralizou = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controle.move(centro, 14);
      });
    }
    return Column(
      children: [
        Expanded(
          child: FlutterMap(
            mapController: _controle,
            options: MapOptions(
              initialCenter: centro,
              initialZoom: 14,
              minZoom: mapa?.minimo.toDouble() ?? 8,
              maxZoom: 18,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            ),
            children: [
              if (_tiles case final tiles?)
                VectorTileLayer(
                  key: ValueKey(noite),
                  theme: noite ? _noite : _dia,
                  tileProviders: TileProviders({'rota': tiles}),
                  fileCacheTtl: Duration.zero,
                ),
              ..._camadasDaRota,
              if (gps != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: centro,
                      width: 24,
                      height: 24,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: cores.link,
                          border: Border.all(color: cores.fundo, width: 4),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (mapa == null || _falha)
          const Text('Sem mapa de fundo. Apenas o traçado e os pontos.'),
        if (mapa != null)
          Text(mapa.credito, style: Theme.of(context).textTheme.bodySmall),
        Row(
          children: [
            Expanded(child: Text(widget.app.situacao)),
            IconButton(
              constraints: const BoxConstraints.tightFor(width: 56, height: 56),
              tooltip: 'Ver rota inteira',
              onPressed: () => _controle.fitCamera(
                CameraFit.coordinates(
                  coordinates: _linha,
                  padding: const EdgeInsets.all(20),
                ),
              ),
              icon: const Icon(Icons.route),
            ),
            IconButton(
              constraints: const BoxConstraints.tightFor(width: 56, height: 56),
              tooltip: 'Minha posição',
              onPressed: gps == null ? null : () => _controle.move(centro, 15),
              icon: const Icon(Icons.my_location),
            ),
          ],
        ),
      ],
    );
  }
}
