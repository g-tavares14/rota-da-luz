import 'dart:convert';

import '../api/cliente_api.dart';
import '../rota/geometria_da_rota.dart';

void _exigir(bool valido) {
  if (!valido) throw const FormatException('Pacote offline inválido.');
}

List<PontoGeo> decodificarLinha(String texto) {
  var indice = 0;
  int diferenca() {
    var valor = 0;
    for (var bits = 0; bits <= 25; bits += 5) {
      _exigir(indice < texto.length);
      final grupo = texto.codeUnitAt(indice++) - 63;
      _exigir(grupo >= 0 && grupo < 64);
      valor |= (grupo & 31) << bits;
      if (grupo < 32) return valor.isOdd ? ~(valor >> 1) : valor >> 1;
    }
    throw const FormatException('Coordenada inválida.');
  }

  var lat = 0;
  var lon = 0;
  final pontos = <PontoGeo>[];
  while (indice < texto.length) {
    lat += diferenca();
    lon += diferenca();
    _exigir(lat.abs() <= 90000000 && lon.abs() <= 180000000);
    pontos.add(PontoGeo(lat / 1e6, lon / 1e6));
  }
  _exigir(pontos.length >= 2);
  return pontos;
}

class MapaLocal {
  MapaLocal(Json dados)
    : hash = dados['sha256'] as String,
      tamanho = dados['bytes'] as int,
      url = dados['url'] as String,
      credito = dados['attribution'] as String,
      minimo = dados['min_zoom'] as int,
      maximo = dados['max_zoom'] as int {
    _exigir(
      RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) &&
          url == '/v1/route/map' &&
          tamanho > 0 &&
          credito.isNotEmpty &&
          minimo >= 0 &&
          maximo >= minimo &&
          maximo <= 30,
    );
  }
  final String hash, url, credito;
  final int tamanho, minimo, maximo;
}

class EtapaLocal {
  EtapaLocal(Json e)
    : numero = e['number'] as int,
      origem = e['start_town'] as String,
      destino = e['end_town'] as String,
      inicio = e['start_m'] as int,
      fim = e['end_m'] as int,
      subida = e['ascent_m'] as int,
      minima = e['min_alt_m'] as int,
      maxima = e['max_alt_m'] as int,
      nota = e['note'] as String? {
    _exigir(
      inicio >= 0 && fim > inicio && origem.isNotEmpty && destino.isNotEmpty,
    );
  }
  final int numero, inicio, fim, subida, minima, maxima;
  final String origem, destino;
  final String? nota;
}

class LocalDaRota {
  LocalDaRota(Json p, {required this.carimbo})
    : nome = p['name'] as String,
      categoria = carimbo ? 'carimbo' : p['kind'] as String,
      descricao = p['description'] as String?,
      metro = p['route_m'] as int,
      provisorio = p['provisional'] as bool,
      ponto = PontoGeo(
        (p['lat'] as num).toDouble(),
        (p['lon'] as num).toDouble(),
      ) {
    _exigir(
      nome.isNotEmpty &&
          metro >= 0 &&
          ponto.lat.abs() <= 90 &&
          ponto.lon.abs() <= 180,
    );
  }
  final String nome, categoria;
  final String? descricao;
  final int metro;
  final bool provisorio, carimbo;
  final PontoGeo ponto;
}

class Pacote {
  Pacote._(this.dados, this.etag) {
    _exigir(dados['format'] == 3 && etag.isNotEmpty);
    final rota = dados['route'] as Json;
    versao = rota['version'] as int;
    provisoria = rota['provisional'] as bool;
    limite = (rota['off_route_m'] as int).toDouble();
    comprimento = rota['length_m'] as int;
    linha = decodificarLinha(rota['line'] as String);
    elevacoes = List<int>.from(rota['elevations_m'] as List<Object?>);
    _exigir(elevacoes.length == linha.length && limite > 0 && comprimento > 0);
    geometria = GeometriaDaRota(linha);
    _exigir(geometria.comprimento > 0);
    etapas = lista('stages').map(EtapaLocal.new).toList();
    _exigir(etapas.isNotEmpty && etapas.last.fim == comprimento);
    for (final (i, etapa) in etapas.indexed) {
      _exigir(
        etapa.numero == i + 1 &&
            etapa.inicio == (i == 0 ? 0 : etapas[i - 1].fim),
      );
    }
    final slugs = <String>{};
    for (final ponto in lista('stamp_points')) {
      final slug = ponto['slug'];
      final raio = ponto['radius_m'];
      _exigir(
        slug is String &&
            RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(slug) &&
            slugs.add(slug) &&
            ponto['town'] is String &&
            ponto['seal_label'] is String? &&
            raio is int &&
            raio >= 30 &&
            raio <= 1000,
      );
    }
    locais = [
      for (final ponto in lista('stamp_points'))
        LocalDaRota(ponto, carimbo: true),
      for (final apoio in lista('pois')) LocalDaRota(apoio, carimbo: false),
    ]..sort((a, b) => a.metro.compareTo(b.metro));
    final numeros = lista('emergency_numbers').map((e) => e['number']).toSet();
    _exigir(numeros.containsAll(['193', '192', '190']));
    _exigir(lista('first_aid').isNotEmpty);
    for (final item in lista('first_aid')) {
      final passos = item['steps'];
      _exigir(
        item['title'] is String &&
            item['when_to_get_help'] is String &&
            passos is List<Object?> &&
            passos.isNotEmpty &&
            passos.every((p) => p is String) &&
            (item['call'] == null || numeros.contains(item['call'])),
      );
    }
    mapa = dados['map'] == null ? null : MapaLocal(dados['map'] as Json);
  }

  factory Pacote.ler(String texto, String etag, {Pacote? anterior}) {
    try {
      final dados = jsonDecode(texto) as Json;
      _exigir(dados.containsKey('map'));
      dados['map'] ??= anterior?.dados['map'];
      return Pacote._(dados, etag);
    } on TypeError {
      throw const FormatException('Conteúdo do pacote incompatível.');
    }
  }

  final Json dados;
  final String etag;
  late final int versao, comprimento;
  late final bool provisoria;
  late final double limite;
  late final List<int> elevacoes;
  late final List<PontoGeo> linha;
  late final GeometriaDaRota geometria;
  late final List<EtapaLocal> etapas;
  late final List<LocalDaRota> locais;
  late final MapaLocal? mapa;
  List<Json> lista(String chave) =>
      List<Json>.from(dados[chave] as List<Object?>);
}
