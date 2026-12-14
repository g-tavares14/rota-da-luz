import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../offline/pacote.dart';
import '../posicao/posicao_da_caminhada.dart';
import 'detector.dart';

/// Adesão local, separada da autorização para compartilhar a posição.
/// Ao suspender a tela, descartar o detector invalida também leituras em voo.
class VerificacaoLocal extends ChangeNotifier {
  VerificacaoLocal(
    this._posicao,
    this._pacote, {
    DateTime Function()? agora,
    Duration Function()? instante,
  }) : _agora = agora ?? DateTime.now,
       _instante = instante ?? _cronometro() {
    _posicao.addListener(_revalidar);
  }

  static Duration Function() _cronometro() {
    final relogio = Stopwatch()..start();
    return () => relogio.elapsed;
  }

  final PosicaoDaCaminhada _posicao;
  final Pacote? Function() _pacote;
  final DateTime Function() _agora;
  final Duration Function() _instante;
  bool _visivel = false;
  Object? _adesao;
  DetectorDeParada? _detector;
  Timer? _relogio;
  bool get ativa => _adesao != null;
  bool get disponivel => DetectorDeParada.disponivel(_pacote());
  bool get pergunta => _detector?.pergunta ?? false;
  bool get aviso => _detector?.aviso ?? false;
  bool get aguardandoGps => _detector?.aguardandoGps ?? true;
  Duration get restante => _detector?.restante(_instante()) ?? Duration.zero;

  void escolher(Object caminhada, bool ligar) {
    if (_posicao.caminhada != caminhada) return;
    if (ligar && (!_posicao.podeUsarGps || !disponivel || !_visivel)) return;
    _adesao = ligar ? caminhada : null;
    _revalidar();
  }

  void _revalidar() {
    if (_adesao != _posicao.caminhada || _posicao.gpsNegado) {
      _adesao = null;
    }
    _atualizar();
    notifyListeners();
  }

  // Chamado pela moldura das abas, inclusive ao cobri-las com o SOS.
  void abasVisiveis(bool visiveis) {
    _visivel = visiveis;
    _atualizar();
  }

  void _atualizar() {
    if (!ativa || !_visivel || !_posicao.podeUsarGps || !disponivel) {
      _parar();
      return;
    }
    if (_detector != null) return;
    final detector = _detector = DetectorDeParada(_pacote()!, _agora());
    const intervalo = Duration(minutes: 1);
    var proxima = _instante() + intervalo;
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) {
      final antes = aguardandoGps;
      detector.passarTempo(_instante());
      if (antes != aguardandoGps || (pergunta && !aviso)) notifyListeners();
      if (_instante() >= proxima) {
        proxima = _instante() + intervalo;
        unawaited(_ler(detector));
      }
    });
    unawaited(_ler(detector));
  }

  void _parar() {
    _relogio?.cancel();
    _relogio = null;
    _detector = null;
  }

  Future<bool> _permitido(DetectorDeParada detector) async {
    final permitido = await PosicaoDaCaminhada.gpsPermitidoAgora();
    if (detector != _detector) return false;
    if (!permitido) {
      _adesao = null;
      _revalidar();
    }
    return permitido;
  }

  // A navegação filtra deslocamentos menores que 5 m. Esta leitura pontual
  // do mesmo GPS não alimenta o mapa, o SOS, os carimbos ou a fila.
  Future<void> _ler(DetectorDeParada detector) async {
    if (!await _permitido(detector) || detector != _detector) return;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (detector == _detector &&
          await _permitido(detector) &&
          detector == _detector) {
        receber(p);
      }
    } on Exception {
      // Sem leitura, não presumir parada. Distinguir falta de sinal de
      // permissão revogada durante a busca.
      if (detector == _detector) await _permitido(detector);
    }
  }

  void receber(Position p) {
    final detector = _detector;
    if (detector == null) return;
    final antes = (aguardandoGps, pergunta, aviso);
    detector.receber(p, _agora(), _instante());
    if (antes != (aguardandoGps, pergunta, aviso)) notifyListeners();
  }

  void mostrarPergunta() {
    _detector?.mostrarPergunta(_instante());
    if (!pergunta) notifyListeners();
  }

  void responder({bool descanso = false}) {
    if (!pergunta) return;
    if (descanso) {
      _detector!.descansar(_instante());
    } else {
      _detector!.reiniciar(_agora());
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _posicao.removeListener(_revalidar);
    _adesao = null;
    _parar();
    super.dispose();
  }
}
