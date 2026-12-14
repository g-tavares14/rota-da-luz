import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api/cliente_api.dart';
import '../offline/pacote.dart';
import 'banco_de_avisos.dart';
import 'publicacoes.dart';

/// Não recebe sessão, etapa nem posição. Só a apresentação filtra o resultado.
class AvisosDaRota extends ChangeNotifier {
  AvisosDaRota(
    this._banco,
    this._api, {
    DateTime Function() relogio = DateTime.now,
    this._ativo = true,
  }) : _agora = relogio;

  final BancoDeAvisos _banco;
  final ClienteApi _api;
  final DateTime Function() _agora;
  Timer? _repeticao;
  Timer? _vencimento;
  bool _ativo;
  bool _fechado = false;
  bool _lerBanco = true;
  bool _consultando = false;
  bool _falhou = false;
  Publicacoes? _copia;

  bool get consultando => _consultando;
  bool get falhou => _falhou;
  Publicacoes? get copia => _copia;
  Iterable<Publicacao> ativos(Pacote pacote) =>
      _copia?.ativos(pacote, _agora()) ?? const [];

  void primeiroPlano(bool ativo) {
    if (_fechado || _ativo == ativo) return;
    _ativo = ativo;
    _repeticao?.cancel();
    _vencimento?.cancel();
    if (ativo) {
      // Reavaliar vencimentos já na retomada, sem esperar pela internet.
      _exibir();
      unawaited(atualizar());
    }
  }

  Future<void> atualizar() async {
    if (_fechado || _consultando || !_ativo) return;
    _repeticao?.cancel();
    _consultando = true;
    notifyListeners();
    try {
      if (_lerBanco) {
        _lerBanco = false;
        try {
          _copia = await _banco.ler();
        } on Exception {
          // A próxima resposta válida pode substituir uma cópia corrompida.
        }
        if (_fechado || !_ativo) return;
        _exibir();
      }
      final dados = await _api.get('/v1/route/notices', statusEsperado: 200);
      if (_fechado) return;
      _copia = await _banco.salvar(dados, _agora().toUtc());
      _falhou = false;
    } on Exception {
      _falhou = true;
    } finally {
      _consultando = false;
      if (!_fechado && _ativo) {
        _repeticao = Timer(
          Duration(seconds: 285 + Random().nextInt(31)),
          atualizar,
        );
        _exibir();
      }
    }
  }

  // O vencimento não pode depender da frequência das consultas ou do GPS.
  void _exibir() {
    _vencimento?.cancel();
    final agora = _agora();
    DateTime? proximo;
    for (final aviso in _copia?.itens ?? const <Publicacao>[]) {
      final fim = aviso.vencimento;
      if (fim.isAfter(agora) && (proximo == null || fim.isBefore(proximo))) {
        proximo = fim;
      }
    }
    if (proximo != null) {
      // Timer trunca frações de milissegundo: arredondar para cima.
      final micros = proximo.difference(agora).inMicroseconds;
      _vencimento = Timer(
        Duration(milliseconds: (micros + 999) ~/ 1000),
        _exibir,
      );
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _fechado = true;
    _vencimento?.cancel();
    _repeticao?.cancel();
    unawaited(_banco.close());
    super.dispose();
  }
}
