import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

// PMTiles v3 mínimo com uma camada MVT vazia no único tile de zoom zero.
final tile = [26, 9, 10, 5, ...ascii.encode('roads'), 120, 2];
final bytes = <int>[
  ...ascii.encode('PMTiles'),
  3,
  for (final n in [127, 5, 132, 2, 134, 0, 134, tile.length, 1, 1, 1])
    ...(ByteData(8)..setUint64(0, n, Endian.little)).buffer.asUint8List(),
  1,
  1,
  1,
  1,
  ...List<int>.filled(27, 0),
  1,
  0,
  1,
  tile.length,
  1,
  123,
  125,
  ...tile,
];
final hash = sha256.convert(bytes).toString();
String pacote({bool mapa = false, int formato = 3}) => jsonEncode({
  'format': formato,
  'route': {
    'version': 1,
    'length_m': 111,
    'provisional': true,
    'off_route_m': 80,
    'line': '???o}@',
    'elevations_m': [1, 2],
  },
  'stages': [
    {
      'number': 1,
      'start_town': 'Origem',
      'end_town': 'Destino',
      'start_m': 0,
      'end_m': 111,
      'ascent_m': 1,
      'min_alt_m': 1,
      'max_alt_m': 2,
    },
  ],
  'stamp_points': [
    {
      'name': 'Estação',
      'slug': 'destino',
      'town': 'Destino',
      'radius_m': 100,
      'route_m': 111,
      'lat': 0,
      'lon': 0.001,
      'provisional': true,
    },
  ],
  'pois': [
    {
      'name': 'Água',
      'kind': 'water',
      'route_m': 10,
      'lat': 0,
      'lon': 0.0001,
      'provisional': true,
    },
  ],
  'emergency_numbers': [
    for (final n in ['193', '192', '190']) {'number': n},
  ],
  'first_aid': [
    {
      'title': 'Cuidados',
      'icon': 'sun',
      'steps': ['Passo inicial'],
      'when_to_get_help': 'Ajuda',
      'call': '192',
    },
  ],
  'map': mapa
      ? {
          'url': '/v1/route/map',
          'bytes': bytes.length,
          'sha256': hash,
          'min_zoom': 8,
          'max_zoom': 15,
          'attribution': 'OSM',
        }
      : null,
});
