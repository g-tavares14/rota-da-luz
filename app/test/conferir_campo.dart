import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:rota_da_luz/api/endereco_da_api.dart';
import 'package:rota_da_luz/offline/banco.dart';
import 'package:rota_da_luz/offline/download.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_map_tiles_pmtiles/vector_map_tiles_pmtiles.dart';
import 'package:vector_tile_renderer/vector_tile_renderer.dart'
    show VectorTileReader;

// Entrada manual: o CI usa só os dados sintéticos de conferir_campo_test.dart.
void main() {
  test('pacote e mapa da API de ensaio', () async {
    const url = String.fromEnvironment('API_URL');
    if (url.isEmpty) fail('Defina API_URL. Veja docs/piloto.md.');
    final base = enderecoDaApi();
    if (base.isScheme('http') &&
        !{'127.0.0.1', 'localhost', '::1'}.contains(base.host)) {
      fail('Use HTTPS fora do computador local.');
    }
    final cliente = http.Client();
    addTearDown(cliente.close);
    final salvo = await conferirCampo(base, cliente);
    final provisorio =
        salvo.provisoria || salvo.locais.any((p) => p.provisorio);
    if (provisorio && !const bool.fromEnvironment('ENSAIO_PROVISORIO')) {
      fail('Pacote com dados provisórios. Não serve para produção.');
    }
    // O resumo não contém dados do aparelho, da conta nem coordenadas.
    stdout.writeln(
      'Pacote v${salvo.versao}, mapa ${salvo.mapa!.hash.substring(0, 16)} '
      '(${salvo.mapa!.tamanho} bytes). '
      '${provisorio ? "DADOS PROVISÓRIOS: só ensaio." : "Sem marca provisória."}',
    );
  }, timeout: const Timeout(Duration(minutes: 12)));
}

Future<Pacote> conferirCampo(
  Uri base,
  http.Client cliente, {
  int zoom = 14,
}) async {
  final pasta = await Directory.systemTemp.createTemp('rota-campo-');
  addTearDown(() => pasta.delete(recursive: true));
  final arquivo = File('${pasta.path}/rota.sqlite');
  final banco = BancoDoPacote(arquivo);
  final rede = _RedeDeEnsaio(cliente);
  final download = DownloadDoPacote(banco, pasta, base, rede);
  try {
    try {
      await download.atualizar(null, (_, _) {});
      throw StateError('Mapa ausente. Confira ROUTE_TILES_FILE na API.');
    } on HttpException {
      if (!rede.interrompido) rethrow;
    }
    expect(await banco.ler(), isNull);
    await download.atualizar(null, (_, _) {});
    if (!rede.retomado) throw StateError('A API não retomou o mapa com 206.');
  } finally {
    await banco.close();
  }

  final reaberto = BancoDoPacote(arquivo);
  addTearDown(reaberto.close);
  final salvo = (await reaberto.ler())!;
  final mapa = salvo.mapa!;
  final tiles = await PmTilesVectorTileProvider.fromSource(
    download.arquivo(mapa).path,
  );
  addTearDown(tiles.archive.close);
  expect(tiles.minimumZoom, mapa.minimo);
  expect(tiles.maximumZoom, mapa.maximo);
  expect(
    zoom,
    inInclusiveRange(mapa.minimo, mapa.maximo),
    reason: 'O mapa não inclui o zoom inicial do app.',
  );
  final linha = salvo.linha;
  for (final ponto in [linha.first, linha[linha.length ~/ 2], linha.last]) {
    final (x, y) = const Epsg3857().latLngToXY(
      LatLng(ponto.lat, ponto.lon),
      (1 << zoom).toDouble(),
    );
    final dados = await tiles.provide(TileIdentity(zoom, x.floor(), y.floor()));
    expect(VectorTileReader().read(dados).layers, isNotEmpty);
  }
  return salvo;
}

// Limita a primeira leitura sem simular a segunda: o app precisa deixar o
// parcial em disco e a API (inclusive o proxy) deve aceitar Range e If-Range.
class _RedeDeEnsaio extends http.BaseClient {
  _RedeDeEnsaio(this.cliente);
  final http.Client cliente;
  bool interrompido = false;
  bool retomado = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest pedido) async {
    pedido.followRedirects = false;
    final resposta = await cliente.send(pedido);
    if (pedido.url.path.endsWith('/v1/route/map')) {
      if (!interrompido && resposta.statusCode == 200) {
        interrompido = true;
        return http.StreamedResponse(
          resposta.stream.take(1).map((bloco) => bloco.take(127).toList()),
          200,
        );
      }
      retomado =
          resposta.statusCode == 206 &&
          pedido.headers.containsKey('range') &&
          pedido.headers.containsKey('if-range');
    }
    return resposta;
  }
}
