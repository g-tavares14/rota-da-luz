import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:vector_map_tiles_pmtiles/vector_map_tiles_pmtiles.dart';

import 'banco.dart';
import 'pacote.dart';

class DownloadDoPacote {
  DownloadDoPacote(this.banco, this.pasta, this.base, this.cliente);
  final BancoDoPacote banco;
  final Directory pasta;
  final Uri base;
  final http.Client cliente;
  static const prazo = Duration(seconds: 30);

  // Os metadados persistidos não garantem que o arquivo continue no aparelho.
  MapaLocal? _mapaDisponivel;
  MapaLocal? get mapaDisponivel => _mapaDisponivel;

  File arquivo(MapaLocal mapa) => File('${pasta.path}/${mapa.hash}.pmtiles');

  Future<http.StreamedResponse> _pedir(
    String caminho,
    Map<String, String> cabecalhos,
  ) {
    final uri = base.replace(
      path: base.path.replaceFirst(RegExp(r'/$'), '') + caminho,
    );
    final pedido = http.Request('GET', uri)..headers.addAll(cabecalhos);
    return cliente.send(pedido).timeout(prazo);
  }

  Future<Pacote> atualizar(
    Pacote? anterior,
    void Function(int, int) progresso, {
    void Function()? aoVerificarMapa,
  }) async {
    final mapaAnterior = anterior?.mapa;
    final integro =
        mapaAnterior == null ||
        await _valido(arquivo(mapaAnterior), mapaAnterior);
    // A leitura local não pode depender de uma resposta do servidor.
    _mapaDisponivel = integro ? mapaAnterior : null;
    aoVerificarMapa?.call();
    final resposta = await _pedir('/v1/route/package', {
      if (anterior != null && integro) 'If-None-Match': anterior.etag,
    });
    if (resposta.statusCode != 200) {
      await resposta.stream.drain<void>().timeout(prazo);
      if (resposta.statusCode == 304 && anterior != null && integro) {
        return anterior;
      }
      throw HttpException('Pacote indisponível (${resposta.statusCode}).');
    }
    final texto = await resposta.stream
        .transform(utf8.decoder)
        .join()
        .timeout(prazo);
    final pacote = Pacote.ler(
      texto,
      resposta.headers['etag'] ?? '',
      anterior: integro ? anterior : null,
    );
    final mapa = pacote.mapa;
    if (mapa != null && (!integro || mapa.hash != mapaAnterior?.hash)) {
      await _baixar(mapa, progresso);
    }
    await banco.salvar(pacote);
    _mapaDisponivel = mapa;
    return pacote;
  }

  Future<bool> _valido(File arquivo, MapaLocal mapa) async =>
      await arquivo.exists() &&
      await arquivo.length() == mapa.tamanho &&
      (await sha256.bind(arquivo.openRead()).first).toString() == mapa.hash;

  Future<void> _baixar(
    MapaLocal mapa,
    void Function(int, int) progresso,
  ) async {
    final destino = arquivo(mapa);
    if (await _valido(destino, mapa)) return;
    final parte = File('${destino.path}.part');
    var inicio = await parte.exists() ? await parte.length() : 0;
    if (inicio >= mapa.tamanho) inicio = 0;
    final resposta = await _pedir(mapa.url, {
      'Accept-Encoding': 'identity',
      if (inicio > 0) ...{
        'Range': 'bytes=$inicio-',
        'If-Range': '"${mapa.hash.substring(0, 16)}"',
      },
    });
    if (resposta.statusCode == 200) {
      inicio = 0;
    } else if (resposta.statusCode != 206 ||
        inicio == 0 ||
        resposta.headers['content-range'] !=
            'bytes $inicio-${mapa.tamanho - 1}/${mapa.tamanho}') {
      await resposta.stream.drain<void>().timeout(prazo);
      if (inicio > 0 &&
          (resposta.statusCode == 416 || resposta.statusCode == 206)) {
        await parte.delete();
      }
      throw const HttpException('Não foi possível baixar o mapa.');
    }
    final saida = await parte.open(
      mode: inicio == 0 ? FileMode.write : FileMode.append,
    );
    var recebidos = inicio;
    try {
      await for (final bloco in resposta.stream.timeout(prazo)) {
        recebidos += bloco.length;
        if (recebidos > mapa.tamanho) {
          throw const FormatException('Mapa maior que o esperado.');
        }
        await saida.writeFrom(bloco);
        progresso(recebidos, mapa.tamanho);
      }
      await saida.flush();
    } finally {
      await saida.close();
    }
    if (recebidos < mapa.tamanho) {
      throw const HttpException('Download interrompido.');
    }
    if (!await _valido(parte, mapa)) {
      await parte.delete();
      throw const FormatException('Mapa corrompido.');
    }
    // Confere também se o leitor instalado consegue abrir este arquivo.
    try {
      final provedor = await PmTilesVectorTileProvider.fromSource(parte.path);
      await provedor.archive.close();
    } on FileSystemException {
      rethrow;
    } on Object {
      await parte.delete();
      throw const FormatException('Arquivo PMTiles incompatível.');
    }
    await parte.rename(destino.path);
  }
}
