// Após flutter pub get em app, a partir da raiz do repositório:
// dart compile exe app/benchmark/geometria_da_rota.dart -o /tmp/gps && /tmp/gps
import 'dart:io';
import 'dart:math' as math;

import 'package:rota_da_luz/rota/geometria_da_rota.dart';

void main() {
  final gpx = File('api/data/rota-provisoria/rota-provisoria.gpx')
      .readAsStringSync();
  final pontos = [
    for (final m in RegExp(
      r'<trkpt lat="([^"]+)" lon="([^"]+)"',
    ).allMatches(gpx))
      PontoGeo(double.parse(m[1]!), double.parse(m[2]!)),
  ];
  final rota = GeometriaDaRota(pontos);
  final lat = pontos.fold(0.0, (s, p) => s + p.lat) / pontos.length;
  final fatorLon = 111320 * math.cos(lat * math.pi / 180);
  // 75% de leituras próximas, 25% deslocadas em até 3,2 km.
  final gps = List.generate(1000, (i) {
    final p = pontos[(i * 797) % pontos.length];
    final passo = i % 4 == 0 ? 320 : 9;
    return PontoGeo(
      p.lat + (i % 17 - 8) * passo / 111320,
      p.lon + (i % 13 - 6) * passo / fatorLon,
    );
  });
  final relogio = Stopwatch()..start();
  final esperadas = [
    for (final p in gps) rota.procurar(p, 0, rota.trechos - 1),
  ];
  void conferir(int i, PosicaoNaRota posicao) {
    final esperada = esperadas[i];
    if (posicao.trecho != esperada.trecho ||
        posicao.distanciaDaRota != esperada.distanciaDaRota ||
        posicao.metrosFeitos != esperada.metrosFeitos) {
      throw StateError('Resultado divergente na consulta $i');
    }
  }

  for (final (i, p) in gps.indexed) {
    conferir(i, rota.localizar(p));
  }
  stdout.writeln(
    '${rota.trechos} trechos; ${gps.length} consultas sem divergências.',
  );
  // GPX, coordenadas, acumulados e verificações fora dos tempos medidos.
  // Na série fria, cada consulta usa uma geometria sem índice.
  for (final modo in ['linear', 'índice frio', 'índice quente']) {
    final tempos = <int>[];
    for (final (i, p) in gps.indexed) {
      final atual = modo == 'índice frio' ? GeometriaDaRota(pontos) : rota;
      final linear = modo == 'linear';
      final antes = relogio.elapsedTicks;
      final posicao = linear
          ? atual.procurar(p, 0, atual.trechos - 1)
          : atual.localizar(p);
      tempos.add(relogio.elapsedTicks - antes);
      conferir(i, posicao);
    }
    tempos.sort();
    String micros(int percentil) =>
        (tempos[tempos.length * percentil ~/ 100 - 1] * 1e6 / relogio.frequency)
            .toStringAsFixed(3);
    stdout.writeln('$modo: p50=${micros(50)} µs; p95=${micros(95)} µs');
  }
}
