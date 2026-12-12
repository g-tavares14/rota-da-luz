import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:rota_da_luz/passaporte/ponto.dart';

import 'pacote_exemplo.dart';

Position leitura(
  DateTime agora, {
  double longitude = 0.001,
  double precisao = 10,
}) => Position(
  longitude: longitude,
  latitude: 0,
  timestamp: agora,
  accuracy: precisao,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  final ponto = Pacote.ler(pacote(), 'v1').carimbos.single;
  test('GPS exige posição recente e precisa dentro do raio', () {
    final agora = DateTime.now();
    expect(ponto.porGps(leitura(agora, precisao: 50), agora)?['distance_m'], 0);
    for (final p in [
      leitura(agora, longitude: 0),
      leitura(agora, precisao: 51),
      leitura(agora, precisao: 0),
      leitura(agora.subtract(const Duration(seconds: 31))),
      leitura(agora.add(const Duration(seconds: 1))),
    ]) {
      expect(ponto.porGps(p, agora), isNull);
    }
  });
  test('código manual preserva zeros e requer de 6 a 12 dígitos', () {
    expect(ponto.manual('000001')?['code'], '000001');
    for (final codigo in ['123', 'abcdef', '1234567890123']) {
      expect(ponto.manual(codigo), isNull);
    }
  });
  test('QR offline confere assinatura, ponto e modalidade', () async {
    final algoritmo = Ed25519();
    final par = await algoritmo.newKeyPair();
    final chave = base64.encode((await par.extractPublicKey()).bytes);
    const texto = 'v1.1.rota-da-luz.destino.test';
    final assinatura = await algoritmo.sign(utf8.encode(texto), keyPair: par);
    final qr =
        '$texto.${base64Url.encode(assinatura.bytes).replaceAll('=', '')}';
    expect((await ponto.porQr(qr, chave: chave))?['qr'], qr);
    for (final invalido in [
      qr.replaceFirst('destino', 'outro'),
      qr.replaceFirst('test', 'official'),
      qr.substring(0, qr.length - 1),
      'https://exemplo.org',
    ]) {
      expect(await ponto.porQr(invalido, chave: chave), isNull);
    }
    expect(await ponto.porQr(qr, chave: '!'), isNull);
    final outra = await algoritmo.newKeyPair();
    expect(
      await ponto.porQr(
        qr,
        chave: base64.encode((await outra.extractPublicKey()).bytes),
      ),
      isNull,
    );
  });
}
