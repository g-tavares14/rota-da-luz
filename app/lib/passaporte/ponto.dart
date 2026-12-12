import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:geolocator/geolocator.dart';

import '../api/cliente_api.dart';
import '../offline/pacote.dart';

const chaveDaAssociacao = String.fromEnvironment('STAMP_PUBLIC_KEY');

class PontoDeCarimbo {
  PontoDeCarimbo(Json ponto, this.versao, bool rotaProvisoria)
    : slug = ponto['slug'] as String,
      cidade = ponto['town'] as String,
      rotulo = (ponto['seal_label'] ?? ponto['town'])! as String,
      raio = (ponto['radius_m'] as num).toDouble(),
      latitude = (ponto['lat'] as num).toDouble(),
      longitude = (ponto['lon'] as num).toDouble(),
      teste = rotaProvisoria || ponto['provisional'] == true;
  final String slug, cidade, rotulo;
  final double raio, latitude, longitude;
  final int versao;
  final bool teste;

  Json _dados(String metodo) => {
    'point': slug,
    'version': versao,
    'provisional': teste,
    'method': metodo,
  };

  Json? porGps(Position posicao, DateTime agora) {
    final idade = agora.difference(posicao.timestamp);
    if (idade.isNegative ||
        idade > const Duration(seconds: 30) ||
        !posicao.accuracy.isFinite ||
        posicao.accuracy <= 0 ||
        posicao.accuracy > raio / 2) {
      return null;
    }
    final distancia = Geolocator.distanceBetween(
      latitude,
      longitude,
      posicao.latitude,
      posicao.longitude,
    );
    if (!distancia.isFinite || distancia > raio) return null;
    return {
      ..._dados('gps'),
      'distance_m': distancia,
      'accuracy_m': posicao.accuracy,
    };
  }

  Json? manual(String codigo) => RegExp(r'^[0-9]{6,12}$').hasMatch(codigo)
      ? {..._dados('manual'), 'code': codigo}
      : null;

  Future<Json?> porQr(String codigo, {String chave = chaveDaAssociacao}) async {
    final texto = 'v1.1.rota-da-luz.$slug.${teste ? 'test' : 'official'}';
    if (!codigo.startsWith('$texto.')) return null;
    final assinatura = codigo.substring(texto.length + 1);
    if (!RegExp(r'^[a-zA-Z0-9_-]{86}$').hasMatch(assinatura)) return null;
    try {
      final bytes = base64.decode(chave);
      final sig = base64Url.decode('$assinatura==');
      if (bytes.length != 32 || base64Url.encode(sig) != '$assinatura==') {
        return null;
      }
      final valida = await Ed25519().verify(
        utf8.encode(texto),
        signature: Signature(
          sig,
          publicKey: SimplePublicKey(bytes, type: KeyPairType.ed25519),
        ),
      );
      return valida ? {..._dados('qr'), 'qr': codigo} : null;
    } on FormatException {
      return null;
    }
  }
}

extension PontosDoPassaporte on Pacote {
  List<PontoDeCarimbo> get carimbos => [
    for (final ponto in lista('stamp_points'))
      PontoDeCarimbo(ponto, versao, provisoria),
  ];
}
