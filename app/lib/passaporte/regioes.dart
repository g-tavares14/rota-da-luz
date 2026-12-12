import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:geolocator/geolocator.dart';
import 'package:native_geofence/native_geofence.dart';
import 'package:path_provider/path_provider.dart';

import '../fila/banco_da_fila.dart';
import '../offline/banco.dart';
import '../offline/pacote.dart';
import '../sessao/cofre.dart';
import '../sessao/credenciais.dart';
import '../sessao/sessao.dart';
import 'ponto.dart';

String idDaRegiao(String conta, Pacote pacote, PontoDeCarimbo ponto) => sha256
    .convert(utf8.encode('$conta|${pacote.etag}|${ponto.slug}'))
    .toString();

/// O sistema pode atrasar uma entrada até depois da troca de conta ou rota.
@pragma('vm:entry-point')
Future<void> aoEntrar(GeofenceCallbackParams evento) async {
  if (evento.event != GeofenceEvent.enter) return;
  try {
    final conta = await _contaAtual();
    if (conta == null ||
        await Geolocator.checkPermission() != LocationPermission.always) {
      return;
    }
    final pasta = await getApplicationSupportDirectory();
    final banco = BancoDoPacote(File('${pasta.path}/rota.sqlite'));
    try {
      final pacote = await banco.ler();
      if (pacote == null) return;
      final ids = evento.geofences.map((r) => r.id).toSet();
      final pontos = pacote.carimbos
          .where((p) => ids.contains(idDaRegiao(conta, pacote, p)))
          .toList();
      if (pontos.isEmpty) return;
      final leitura = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (await _contaAtual() != conta ||
          (await banco.ler())?.etag != pacote.etag) {
        return;
      }
      final fila = BancoDaFila.abrir('${pasta.path}/fila.sqlite');
      try {
        for (final ponto in pontos) {
          final dados = ponto.porGps(leitura, DateTime.now());
          if (dados != null) fila.carimbar(conta, dados, leitura.timestamp);
        }
      } finally {
        fila.fechar();
      }
    } finally {
      await banco.close();
    }
  } on Exception {
    // A verificação em primeiro plano continua disponível.
  }
}

Future<String?> _contaAtual() async {
  final texto = await CofreSeguro().ler(Sessao.chaveNoCofre);
  if (texto == null) return null;
  final credenciais = Credenciais.lerGuardadas(texto);
  return credenciais?.cadastroCompleto == true ? credenciais!.contaId : null;
}

class Regioes {
  Future<void> _pendente = Future<void>.value();
  bool ativas = false;

  Future<void> atualizar(String? conta, Pacote? pacote) {
    return _pendente = _pendente.then((_) async {
      ativas = false;
      if (!Platform.isAndroid && !Platform.isIOS) return;
      try {
        final manager = NativeGeofenceManager.instance;
        await manager.initialize();
        final pontos = <String, PontoDeCarimbo>{
          if (conta != null && pacote != null)
            for (final ponto in pacote.carimbos)
              idDaRegiao(conta, pacote, ponto): ponto,
        };
        final ids = (await manager.getRegisteredGeofenceIds()).toSet();
        for (final id in ids.where((id) => !pontos.containsKey(id))) {
          await manager.removeGeofenceById(id);
        }
        for (final entrada in pontos.entries) {
          if (ids.contains(entrada.key)) continue;
          final p = entrada.value;
          await manager.createGeofence(
            Geofence(
              id: entrada.key,
              location: Location(latitude: p.latitude, longitude: p.longitude),
              radiusMeters: p.raio,
              triggers: const {GeofenceEvent.enter},
              iosSettings: const IosGeofenceSettings(initialTrigger: true),
              androidSettings: const AndroidGeofenceSettings(
                initialTriggers: {GeofenceEvent.enter},
              ),
            ),
            aoEntrar,
          );
        }
        ativas = pontos.isNotEmpty;
      } on Exception {
        // A ausência de suporte não deve impedir o uso do QR.
      }
    });
  }
}
