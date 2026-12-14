import 'dart:convert';

import 'package:geolocator/geolocator.dart';

import '../api/cliente_api.dart';
import '../fila/uuid_v7.dart';

const validadeSos = Duration(minutes: 5);

String? celularValido(String? numero) =>
    numero != null && RegExp(r'^\+55[1-9][0-9]9[0-9]{8}$').hasMatch(numero)
    ? numero
    : null;

Json? leituraValida(Position? p, DateTime agora) {
  if (p == null ||
      p.timestamp.isAfter(agora) ||
      agora.difference(p.timestamp) > validadeSos ||
      !p.latitude.isFinite ||
      p.latitude.abs() > 90 ||
      !p.longitude.isFinite ||
      p.longitude.abs() > 180 ||
      !p.accuracy.isFinite ||
      p.accuracy <= 0) {
    return null;
  }
  return {
    'lat': p.latitude,
    'lon': p.longitude,
    'accuracy_m': p.accuracy,
    'recorded_at': p.timestamp.toUtc().toIso8601String(),
  };
}

String descricaoPosicao(Json? posicao, DateTime agora) {
  if (posicao == null) return 'Posição indisponível. Referência: ';
  final hora = DateTime.parse(posicao['recorded_at']! as String);
  if (hora.isAfter(agora) || agora.difference(hora) > validadeSos) {
    return 'Posição indisponível. Referência: ';
  }
  final br = hora.toUtc().subtract(const Duration(hours: 3));
  final horario = br.toIso8601String().substring(11, 19);
  final nome = agora.difference(hora) > const Duration(seconds: 30)
      ? 'Última posição conhecida'
      : 'Posição recente';
  final precisao = (posicao['accuracy_m']! as num).ceil();
  final ponto =
      "${(posicao['lat']! as num).toStringAsFixed(6)},${(posicao['lon']! as num).toStringAsFixed(6)}";
  return '$nome às $horario (Brasília), precisão de $precisao m.\n$ponto\nhttps://maps.google.com/?q=$ponto';
}

/// O mesmo identificador acompanha o SMS, a criação e cada nova tentativa.
class PedidoSos {
  PedidoSos._(this.conta, this.id, this.hora, this.posicao, this.bateria);
  factory PedidoSos.criar(
    String? conta,
    DateTime agora,
    Position? gps,
    int? bateria,
  ) => PedidoSos._(
    conta,
    uuidV7(agora: agora),
    agora.toUtc(),
    leituraValida(gps, agora),
    bateria != null && bateria >= 0 && bateria <= 100 ? bateria : null,
  );

  final String? conta;
  final String id;
  final DateTime hora;
  final Json? posicao;
  final int? bateria;

  Json get corpo => {
    'id': id,
    'recorded_at': hora.toIso8601String(),
    'position': posicao,
    'battery_pct': bateria,
  };
  String guardar() => jsonEncode({...corpo, 'conta': conta});

  static PedidoSos? restaurar(String texto, String conta, DateTime agora) {
    final dados = jsonDecode(texto);
    if (dados case {
      'conta': final String dona,
      'id': final String id,
      'recorded_at': final String data,
      'position': final Json? local,
      'battery_pct': final int? carga,
    }) {
      final hora = DateTime.tryParse(data);
      if (dona != conta ||
          hora == null ||
          !hora.isUtc ||
          hora.isAfter(agora) ||
          agora.difference(hora) >= validadeSos ||
          !RegExp(
            r'^[a-f0-9]{8}-[a-f0-9]{4}-7[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
          ).hasMatch(id)) {
        return null;
      }
      if (local != null) {
        if (local case {
          'lat': num _,
          'lon': num _,
          'accuracy_m': num _,
          'recorded_at': final String instante,
        }) {
          if (DateTime.tryParse(instante) == null) return null;
        } else {
          return null;
        }
      }
      return PedidoSos._(conta, id, hora, local, carga);
    }
    return null;
  }
}
