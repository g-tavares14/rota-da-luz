import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/offline/banco.dart';
import 'package:rota_da_luz/offline/pacote.dart';

import 'pacote_exemplo.dart';

void main() {
  test('polyline6 da API e linha truncada', () {
    final pontos = decodificarLinha('_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI');
    expect(pontos.first.lat, 38.5);
    expect(pontos.last.lon, -126.453);
    expect(() => decodificarLinha('???~'), throwsFormatException);
    expect(() => Pacote.ler(pacote(formato: 4), 'abc'), throwsFormatException);
    expect(() => Pacote.ler('{}', 'abc'), throwsFormatException);
  });

  test('grava e reabre o pacote no SQLite do aparelho', () async {
    final pasta = await Directory.systemTemp.createTemp('pacote-');
    final arquivo = File('${pasta.path}/rota.sqlite');
    final banco = BancoDoPacote(arquivo);
    try {
      expect(await banco.ler(), isNull);
      await banco.salvar(Pacote.ler(pacote(), 'W/"1"'));
    } finally {
      await banco.close();
    }
    final reaberto = BancoDoPacote(arquivo);
    try {
      final salvo = (await reaberto.ler())!;
      expect(salvo.etag, 'W/"1"');
      expect(salvo.etapas.single.destino, 'Destino');
      expect(salvo.locais.first.nome, 'Água');
    } finally {
      await reaberto.close();
      await pasta.delete(recursive: true);
    }
  });
}
