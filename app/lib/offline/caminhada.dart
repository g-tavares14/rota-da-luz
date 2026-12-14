import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../api/cliente_api.dart';
import '../api/endereco_da_api.dart';
import '../avisos/avisos_da_rota.dart';
import '../avisos/banco_de_avisos.dart';
import '../certificado/certificado.dart';
import '../fila/banco_da_fila.dart';
import '../fila/fila_de_saida.dart';
import '../inatividade/verificacao.dart';
import '../passaporte/ponto.dart';
import '../passaporte/regioes.dart';
import '../posicao/posicao_da_caminhada.dart';
import '../rota/geometria_da_rota.dart';
import '../sessao/cliente_da_sessao.dart';
import '../sessao/sessao.dart';
import '../sos/alerta.dart';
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
  Caminhada(this.sessao, this.cliente) : ensaio = ensaioDeCertificados;

  @visibleForTesting
  Caminhada.semRede(
    this.sessao,
    this.cliente,
    BancoDaFila banco, {
    this.ensaio = false,
  }) : _bancoFila = banco,
       _conta = sessao.credenciais?.contaId {
    if (ensaio) _iniciarFila();
  }

  final bool ensaio;
  CertificadoDaConta? certificado;

  void _iniciarFila() {
    _fila ??= FilaDeSaida(
      banco: _bancoFila!,
      cliente: cliente,
      sessao: sessao,
      certificados: ensaio,
    );
    if (ensaio) {
      certificado ??= CertificadoDaConta(
        _bancoFila!,
        _fila!,
        cliente,
        sessao,
        () => pacote,
      );
    } else {
      _bancoFila!.limparPdfs();
    }
  }

  PosicaoDaCaminhada? _posicao;
  PosicaoDaCaminhada get posicao =>
      _posicao ??= PosicaoDaCaminhada(sessao, cliente, () => pacote);
  VerificacaoLocal? _verificacao;
  VerificacaoLocal get verificacao =>
      _verificacao ??= VerificacaoLocal(posicao, () => pacote);
  AlertaSos? _sos;
  AlertaSos get sos =>
      _sos ??= AlertaSos(sessao, cliente, idDaCaminhada: posicao.idParaSos);
  final Sessao sessao;
  final ClienteDaSessao cliente;
  final _http = http.Client();
  DownloadDoPacote? download;
  AvisosDaRota? avisos;
  Progresso? _progresso;
  Progresso? get progresso => _progresso;
  set progresso(Progresso? novo) {
    // Até uma segunda rota oficial precisa de novas adesões à caminhada.
    if (pacote != null && !identical(novo?.pacote, pacote)) {
      _posicao?.encerrar();
    }
    _progresso = novo;
  }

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

  final regioes = Regioes();
  void Function(String slug)? aoCarimbar;
  String? erroCarimbo;
  Map<(String, bool), Selo> get selos =>
      _conta == null ? {} : _bancoFila?.passaporte(_conta!) ?? {};

  bool registrar(Json dados, {DateTime? quando}) {
    final conta = _conta;
    final banco = _bancoFila;
    if (_fechado ||
        banco == null ||
        conta == null ||
        conta != sessao.credenciais?.contaId ||
        !sessao.cadastroCompleto) {
      return false;
    }
    erroCarimbo = null;
    try {
      final novo = banco.carimbar(conta, dados, quando ?? DateTime.now());
      if (novo) {
        _avisar();
        _sincronizar(imediato: true);
      }
      return novo;
    } on Exception {
      erroCarimbo =
          'Não foi possível guardar o carimbo. Confira o espaço livre.';
      _avisar();
      return false;
    }
  }

  void verificarPontos(Position leitura) {
    final atual = pacote;
    if (_fechado || atual == null || !_ativo) return;
    final existentes = selos;
    for (final ponto in atual.carimbos) {
      final estado = existentes[(ponto.slug, ponto.teste)]?.estado;
      if (estado != null && estado != 'expired') continue;
      final dados = ponto.porGps(leitura, DateTime.now());
      if (dados != null && registrar(dados, quando: leitura.timestamp)) {
        aoCarimbar?.call(ponto.slug);
        break;
      }
    }
  }

  void _avisar() {
    if (!_fechado) notifyListeners();
  }

  Future<void> iniciar() async {
    WidgetsBinding.instance.addObserver(this);
    sessao.addListener(_mudouConta);
    posicao.foco(
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    unawaited(sos.restaurar());
    _rede ??= Connectivity().onConnectivityChanged.listen((tipos) {
      if (!_fechado && !tipos.contains(ConnectivityResult.none)) {
        unawaited(sos.tentar());
        posicao.reconectar();
        _sincronizar();
        unawaited(avisos?.atualizar());
      }
    }, onError: (Object _) {});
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
      if (salvo != null) {
        progresso = Progresso(salvo);
        _iniciarAvisos(download!);
      }
      _bancoFila ??= BancoDaFila.abrir('${pasta.path}/fila.sqlite');
      _iniciarFila();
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

  void _iniciarAvisos(DownloadDoPacote fonte) {
    if (avisos != null || _fechado) return;
    avisos = AvisosDaRota(
      BancoDeAvisos(File('${fonte.pasta.path}/avisos.sqlite')),
      ClienteApi(endereco: fonte.base, clienteHttp: fonte.cliente),
      ativo: _ativo,
    );
    unawaited(avisos!.atualizar());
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
      }, aoVerificarMapa: _avisar);
      if (!identical(novo, pacote)) {
        if (_fechado) return;
        progresso = Progresso(novo);
        _iniciarAvisos(fonte);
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

  void _sincronizar({bool imediato = false}) {
    if (_fila == null || !sessao.aberta || _fechado) return;
    _envio ??= (imediato ? _fila!.enviar() : _fila!.aoVoltarOSinal())
        .catchError((Object _) {
          // Os itens continuam no banco para a próxima tentativa.
        })
        .whenComplete(() {
          _envio = null;
          _avisar();
        });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    posicao.foco(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.inactive) return;
    _ativo = state == AppLifecycleState.resumed;
    avisos?.primeiroPlano(_ativo);
    if (_ativo) {
      unawaited(sos.tentar());
      _avisar();
      _sincronizar();
    }
    unawaited(localizar());
  }

  Future<void> localizar({bool pedir = false}) async {
    final geracao = ++_geracao;
    final anterior = _gps;
    _gps = null;
    await anterior?.cancel();
    if (_fechado || geracao != _geracao) return;
    if (!sessao.cadastroCompleto) {
      await regioes.atualizar(null, null);
      return;
    }
    if (!_ativo) return;
    try {
      final ligado = await Geolocator.isLocationServiceEnabled();
      if (_fechado || geracao != _geracao) return;
      var permissao = await Geolocator.checkPermission();
      // Durante as consultas a pessoa pode sair da conta ou bloquear a tela.
      if (_fechado || geracao != _geracao) return;
      if (pedir && ligado && permissao == LocationPermission.denied) {
        permissao = await Geolocator.requestPermission();
      }
      if (_fechado || geracao != _geracao) return;
      servicoDesligado = !ligado;
      unawaited(
        regioes
            .atualizar(
              permissao == LocationPermission.always && !servicoDesligado
                  ? _conta
                  : null,
              pacote,
            )
            .then((_) => _avisar()),
      );
      ajustes = permissao == LocationPermission.deniedForever;
      posicao.gps(
        ligado &&
            (permissao == LocationPermission.always ||
                permissao == LocationPermission.whileInUse),
      );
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
                sos.receber(p);
                verificarPontos(p);
                posicao.receber(p);
                verificacao.receber(p);
                atual.atualizar(PontoGeo(p.latitude, p.longitude), p.accuracy);
                situacao = p.accuracy > atual.pacote.limite / 2
                    ? 'GPS impreciso'
                    : 'GPS ativo';
                _avisar();
              },
              onError: (Object _) {
                if (_fechado || geracao != _geracao) return;
                posicao.gps(false);
                situacao = 'GPS indisponível. Tente novamente.';
                _avisar();
              },
            );
      } else {
        situacao = 'Sem permissão de localização. Consulta manual disponível.';
      }
    } on Exception {
      if (_fechado || geracao != _geracao) return;
      posicao.gps(false);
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
    certificado?.dispose();
    _verificacao?.dispose();
    _posicao?.dispose();
    _sos?.dispose();
    avisos?.dispose();
    sessao.removeListener(_mudouConta);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_gps?.cancel());
    unawaited(_rede?.cancel());
    _http.close();
    unawaited(download?.banco.close());
    unawaited(
      Future.wait<void>([?_envio, ?_fila?.emCurso])
          .whenComplete(() => _bancoFila?.fechar())
          .then<void>((_) {}, onError: (Object _) {}),
    );
    super.dispose();
  }
}
