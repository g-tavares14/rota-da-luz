import 'package:geolocator/geolocator.dart';

import '../offline/pacote.dart';

/// Uma adesão em primeiro plano. O dono descarta o detector ao interromper
/// a caminhada. Todos os instantes vêm do mesmo cronômetro monotônico.
class DetectorDeParada {
  DetectorDeParada(this._pacote, this._ultimaMedicao);

  static const _intervalo = Duration(seconds: 90);
  static const _prazo = Duration(minutes: 15);

  static bool _apoio(LocalDaRota local) =>
      !local.provisorio &&
      const {
        'support',
        'lodging',
        'food',
        'water',
        'health',
      }.contains(local.categoria);

  static bool disponivel(Pacote? pacote) =>
      pacote != null && !pacote.provisoria && pacote.locais.any(_apoio);

  final Pacote _pacote;
  DateTime _ultimaMedicao;
  Duration? _recebida, _perguntarEm, _vencimento;
  Position? _referencia;
  bool _aviso = false;

  bool get aguardandoGps => _recebida == null;
  bool get pergunta => _referencia != null && _perguntarEm == null;
  bool get aviso => _aviso;

  void reiniciar(DateTime agora) {
    _ultimaMedicao = agora;
    _perderSinal();
  }

  void _perderSinal() {
    _recebida = null;
    _interromper();
  }

  void _interromper() {
    _referencia = null;
    _perguntarEm = _vencimento = null;
    _aviso = false;
  }

  void passarTempo(Duration instante) {
    if (_recebida != null && instante - _recebida! > _intervalo) {
      _perderSinal();
    }
  }

  void mostrarPergunta(Duration instante) {
    passarTempo(instante);
    if (pergunta) _vencimento ??= instante + _prazo;
  }

  Duration restante(Duration instante) {
    if (_vencimento == null) return _prazo;
    final falta = _vencimento! - instante;
    return falta.isNegative ? Duration.zero : falta;
  }

  void descansar(Duration instante) {
    passarTempo(instante);
    if (!pergunta) return;
    _aviso = false;
    _vencimento = null;
    _perguntarEm = instante + const Duration(hours: 1);
  }

  void receber(Position leitura, DateTime agora, Duration instante) {
    passarTempo(instante);
    final hora = leitura.timestamp;
    if (!hora.isAfter(_ultimaMedicao) || !disponivel(_pacote)) return;
    final idade = agora.difference(hora);
    if (hora.difference(_ultimaMedicao) > _intervalo) _interromper();
    if (!idade.isNegative) _ultimaMedicao = hora;
    if (idade.isNegative ||
        idade > const Duration(seconds: 30) ||
        !leitura.accuracy.isFinite ||
        leitura.accuracy <= 0 ||
        leitura.accuracy > 20 ||
        leitura.accuracy > _pacote.limite / 2 ||
        !leitura.latitude.isFinite ||
        leitura.latitude.abs() > 90 ||
        !leitura.longitude.isFinite ||
        leitura.longitude.abs() > 180) {
      _perderSinal();
      return;
    }
    _recebida = instante;

    double distancia(double lat, double lon) => Geolocator.distanceBetween(
      leitura.latitude,
      leitura.longitude,
      lat,
      lon,
    );
    for (final local in _pacote.locais.where(_apoio)) {
      final metros = distancia(local.ponto.lat, local.ponto.lon);
      if (!metros.isFinite || metros - leitura.accuracy <= 150) {
        _interromper();
        return;
      }
    }

    // A referência fica fixa: vários passos curtos também são movimento.
    final inicio = _referencia;
    final mesmaParada =
        inicio != null &&
        distancia(inicio.latitude, inicio.longitude) +
                inicio.accuracy +
                leitura.accuracy <=
            50;
    if (!mesmaParada) {
      _interromper();
      _referencia = leitura;
      _perguntarEm = instante + const Duration(hours: 2);
      return;
    }

    // Uma leitura antiga entregue depois do prazo não confirma a parada.
    final medidaEm = instante - idade;
    if (_perguntarEm != null && medidaEm >= _perguntarEm!) {
      _perguntarEm = null;
    } else if (_vencimento != null && medidaEm >= _vencimento!) {
      _aviso = true;
    }
  }
}
