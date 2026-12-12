import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../api/endereco_da_api.dart';
import '../fila/banco_da_fila.dart';
import '../fila/fila_de_saida.dart';
import '../rota/geometria_da_rota.dart';
import '../sessao/cliente_da_sessao.dart';
import '../sessao/sessao.dart';
import 'banco.dart';
import 'download.dart';
import 'pacote.dart';

class Progresso {
  Progresso(this.pacote);
  final Pacote pacote;
  late final _cursor = CursorNaRota(
    pacote.geometria,
    longeDaJanela: pacote.limite,
  );
  PosicaoNaRota? posicao;
  PontoGeo? gps;
  bool desvio = false;
  int _fora = 0;

  double? get metros => posicao == null
      ? null
      : posicao!.metrosFeitos *
            pacote.comprimento /
            pacote.geometria.comprimento;

  void atualizar(PontoGeo ponto, double precisao) {
    if (!precisao.isFinite || precisao < 0 || precisao > pacote.limite / 2) {
      _fora = 0;
      return;
    }
    gps = ponto;
    final atual = _cursor.atualizar(ponto);
    posicao = atual;
    if (atual.distanciaDaRota > pacote.limite + precisao) {
      if (++_fora >= 2) desvio = true;
    } else {
      _fora = 0;
      if (atual.distanciaDaRota + precisao <= pacote.limite) desvio = false;
    }
  }
}

class Caminhada extends ChangeNotifier with WidgetsBindingObserver {
  Caminhada(this.sessao, this.cliente);
  final Sessao sessao;
  final ClienteDaSessao cliente;
  final _http = http.Client();
  DownloadDoPacote? download;
  Progresso? progresso;
  Pacote? get pacote => progresso?.pacote;
  String? erro;
  bool ocupado = false;
  double? fracao;
  int total = 0;
  String situacao = 'Localização desativada';
  bool ajustes = false;
  bool servicoDesligado = false;
  StreamSubscription<Position>? _gps;
  StreamSubscription<List<ConnectivityResult>>? _rede;
  FilaDeSaida? _fila;
  BancoDaFila? _bancoFila;
  Future<void>? _envio;
  bool _ativo = true;
  bool _fechado = false;
  int _geracao = 0;
  String? _conta;

  void _avisar() {
    if (!_fechado) notifyListeners();
  }

  Future<void> iniciar() async {
    WidgetsBinding.instance.addObserver(this);
    sessao.addListener(_mudouConta);
    await _abrir();
  }

  Future<void> _abrir() async {
    ocupado = true;
    erro = null;
    _avisar();
    try {
      final pasta = await getApplicationSupportDirectory();
      if (_fechado) return;
      download ??= DownloadDoPacote(
        BancoDoPacote(File('${pasta.path}/rota.sqlite')),
        pasta,
        enderecoDaApi(),
        _http,
      );
      Pacote? salvo;
      try {
        salvo = await download!.banco.ler();
      } on FormatException {
        erro = 'Pacote local incompatível. Baixe uma nova versão.';
      }
      if (_fechado) return;
      if (salvo != null) progresso = Progresso(salvo);
      _bancoFila ??= BancoDaFila.abrir('${pasta.path}/fila.sqlite');
      _fila ??= FilaDeSaida(
        banco: _bancoFila!,
        cliente: cliente,
        sessao: sessao,
      );
      _rede ??= Connectivity().onConnectivityChanged.listen((tipos) {
        if (!tipos.contains(ConnectivityResult.none)) _sincronizar();
      }, onError: (Object _) {});
      _mudouConta();
    } on Exception {
      erro =
          'Não foi possível abrir os dados locais. Verifique o espaço livre.';
    } finally {
      ocupado = false;
      _avisar();
    }
    if (pacote != null && !_fechado && erro == null) await atualizar();
  }

  Future<void> atualizar() async {
    if (ocupado || _fechado) return;
    final fonte = download;
    if (fonte == null || _fila == null) {
      await _abrir();
      if (erro != null || pacote != null) return;
      return atualizar();
    }
    ocupado = true;
    fracao = null;
    erro = null;
    _avisar();
    try {
      final novo = await fonte.atualizar(pacote, (bytes, tamanho) {
        total = tamanho;
        fracao = bytes / tamanho;
        _avisar();
      });
      if (!identical(novo, pacote)) {
        progresso = Progresso(novo);
        unawaited(localizar());
      }
    } on FileSystemException {
      erro = 'Não foi possível salvar o mapa. Confira o espaço livre.';
    } on FormatException {
      erro =
          'Pacote inválido ou incompatível. Tente novamente ou atualize o app.';
    } on Exception {
      erro = 'Não foi possível atualizar. Confira a conexão e tente novamente.';
    } finally {
      ocupado = false;
      _avisar();
    }
  }

  void _mudouConta() {
    final id = sessao.credenciais?.contaId;
    if (_conta != id) {
      _conta = id;
      if (pacote != null) progresso = Progresso(pacote!);
      _avisar();
      _sincronizar();
    }
    unawaited(localizar());
  }

  void _sincronizar() {
    if (_fila == null || !sessao.aberta || _fechado) return;
    _envio ??= _fila!
        .aoVoltarOSinal()
        .catchError((Object _) {
          // Os itens continuam no banco para a próxima tentativa.
        })
        .whenComplete(() => _envio = null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _ativo = state == AppLifecycleState.resumed;
    if (_ativo) _sincronizar();
    unawaited(localizar());
  }

  Future<void> localizar({bool pedir = false}) async {
    final geracao = ++_geracao;
    final anterior = _gps;
    _gps = null;
    await anterior?.cancel();
    if (_fechado || geracao != _geracao) return;
    if (!_ativo || !sessao.cadastroCompleto) return;
    try {
      servicoDesligado = !await Geolocator.isLocationServiceEnabled();
      var permissao = await Geolocator.checkPermission();
      if (pedir && permissao == LocationPermission.denied) {
        permissao = await Geolocator.requestPermission();
      }
      if (_fechado || geracao != _geracao) return;
      ajustes = permissao == LocationPermission.deniedForever;
      if ((servicoDesligado ||
              permissao == LocationPermission.denied ||
              ajustes) &&
          pacote != null) {
        progresso = Progresso(pacote!);
      }
      if (servicoDesligado) {
        situacao = 'Ative o GPS nos ajustes do celular.';
      } else if (permissao == LocationPermission.always ||
          permissao == LocationPermission.whileInUse) {
        if (progresso == null) {
          situacao = 'Localização permitida durante o uso';
          _avisar();
          return;
        }
        situacao = 'Buscando posição pelo GPS…';
        _gps =
            Geolocator.getPositionStream(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                distanceFilter: 5,
              ),
            ).listen(
              (p) {
                if (geracao != _geracao) return;
                final atual = progresso;
                if (atual == null) return;
                atual.atualizar(PontoGeo(p.latitude, p.longitude), p.accuracy);
                situacao = p.accuracy > atual.pacote.limite / 2
                    ? 'GPS impreciso'
                    : 'GPS ativo';
                _avisar();
              },
              onError: (Object _) {
                situacao = 'GPS indisponível. Tente novamente.';
                _avisar();
              },
            );
      } else {
        situacao = 'Sem permissão de localização. Consulta manual disponível.';
      }
    } on Exception {
      situacao = 'Localização indisponível.';
    }
    _avisar();
  }

  Future<void> configurarGps() async {
    if (!servicoDesligado && !ajustes) return localizar(pedir: true);
    try {
      final abriu = servicoDesligado
          ? await Geolocator.openLocationSettings()
          : await Geolocator.openAppSettings();
      if (abriu) return;
    } on Exception {
      // O sistema pode não aceitar um atalho para os ajustes.
    }
    situacao = 'Abra os ajustes do celular e verifique a localização.';
    _avisar();
  }

  @override
  void dispose() {
    _fechado = true;
    _geracao++;
    sessao.removeListener(_mudouConta);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_gps?.cancel());
    unawaited(_rede?.cancel());
    _http.close();
    unawaited(download?.banco.close());
    unawaited(
      (_envio ?? Future<void>.value()).whenComplete(() => _bancoFila?.fechar()),
    );
    super.dispose();
  }
}
