import 'dart:convert';

import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/offline/pacote.dart';

import 'pacote_exemplo.dart';

final consulta = DateTime.utc(2026, 12, 14, 15);

Json publicacao({
  String tipo = 'weather',
  String fim = '2026-12-14T23:00:00Z',
}) => {
  'id': '7ba28fd9-5602-4d03-9362-a9ac490639da',
  'stages': [5, 6],
  'kind': tipo,
  'title': 'Chuva forte',
  'message': 'Procure abrigo.',
  'published_at': '2026-12-14T14:59:00.123456Z',
  'expires_at': fim,
};

Json trecho(int n) => {
  'number': n,
  'start_town': 'Vila $n',
  'end_town': 'Vila ${n + 1}',
};

Json resposta({List<Json>? avisos}) => {
  'route_version': 1,
  'stages': [for (var n = 1; n <= 7; n++) trecho(n)],
  'notices': avisos ?? [publicacao()],
};

Pacote rotaDeTeste({int versao = 1, int? mudarOrigem, int? mudarDestino}) {
  final dados = jsonDecode(pacote()) as Json;
  (dados['route']! as Json)['version'] = versao;
  final base = (dados['stages']! as List<Object?>).single! as Json;
  dados['stages'] = [
    for (var n = 1; n <= 7; n++)
      {
        ...base,
        ...trecho(n),
        'start_m': 15 * (n - 1),
        'end_m': n == 7 ? 111 : 15 * n,
        if (n == mudarOrigem) 'start_town': 'Outra vila',
        if (n == mudarDestino) 'end_town': 'Novo destino',
      },
  ];
  return Pacote.ler(jsonEncode(dados), 'v$versao');
}
