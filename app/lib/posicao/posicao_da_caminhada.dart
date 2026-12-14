import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../api/falha_da_api.dart';
import '../fila/item_da_fila.dart';
import '../fila/politica_de_repeticao.dart';
import '../fila/uuid_v7.dart';
import '../offline/pacote.dart';
import '../sessao/cliente_da_sessao.dart';
import '../sessao/sessao.dart';

/// Consentimento e fila de um único item em memória. Nem a adesão nem
/// uma coordenada da caminhada sobrevivem à troca de conta ou ao reinício.
class PosicaoDaCaminhada extends ChangeNotifier {
  PosicaoDaCaminhada(
    this._sessao,
    this._cliente,
    this._pacote, {
    DateTime Function()? agora,
    PoliticaDeRepeticao? politica,
  }) : _agora = agora ?? DateTime.now,
       _politica = politica ?? PoliticaDeRepeticao() {
    _sessao.addListener(_revalidar);
  }

  final Sessao _sessao;
  final ClienteDaSessao _cliente;
  final Pacote? Function() _pacote;
  final DateTime Function() _agora;
  final PoliticaDeRepeticao _politica;

  static const _intervalo = Duration(minutes: 5);
  static const _falhasParaODisjuntor = 3;
  static const _pausa = Duration(minutes: 5);
  static const _validade = Duration(minutes: 10);
  static const _idade = Duration(seconds: 30);

  int? _sessaoInicial;
  Object? _caminhada;
  Object? get caminhada => _caminhada;
  String? _adesao;
  bool get compartilhando => _adesao != null;
  bool _emFoco = false;
  // Ao retomar, null distingue uma verificação pendente de uma recusa.
  bool? _gps;
  bool get gpsNegado => _gps == false;
  bool get podeUsarGps => _emFoco && _gps == true && _valida;
  bool get podeCompartilhar => podeUsarGps;
  bool get _valida =>
      _caminhada != null &&
      _sessaoInicial == _sessao.geracao &&
      _sessao.cadastroCompleto &&
      _pacote()?.provisoria == false;

  DateTime? _desde, _proxima, _tentarApos;
  ItemDaFila? _pendente;
  Timer? _expurgo, _repeticao;
  int _falhas = 0;
  bool _recebida = false;
  String get situacao {
    if (!podeCompartilhar) return 'Compartilhamento pausado';
    if (_pendente != null) return 'Posição aguardando envio';
    return _recebida
        ? 'Última posição recebida pela associação'
        : 'Aguardando nova posição do GPS';
  }

  void iniciar() {
    if (!_emFoco ||
        !_sessao.cadastroCompleto ||
        _caminhada != null ||
        _pacote()?.provisoria != false) {
      return;
    }
    _caminhada = Object();
    _sessaoInicial = _sessao.geracao;
    notifyListeners();
  }

  // Uma confirmação aberta antes de trocar de conta ou encerrar a
  // caminhada nunca autoriza a caminhada seguinte.
  void autorizar(Object caminhada) {
    if (caminhada != _caminhada || !podeCompartilhar || compartilhando) return;
    _desde = _agora();
    _adesao = uuidV7(agora: _desde);
    notifyListeners();
  }

  String? idParaSos(String conta) =>
      podeCompartilhar && _sessao.credenciais?.contaId == conta
      ? _adesao
      : null;

  void _revalidar() {
    if (_caminhada != null && !_valida) {
      _gps = false;
      encerrar();
    }
  }

  void foco(bool ativo) {
    _emFoco = ativo;
    _gps = null;
    _repeticao?.cancel();
    if (_caminhada != null) notifyListeners();
  }

  /// A autorização do sistema é verificada pelo fluxo existente do mapa.
  /// Não retoma uma pendência antes da nova verificação ao voltar ao app.
  void gps(bool permitido) {
    if (!_emFoco) return;
    _revalidar();
    if (!permitido && compartilhando) {
      _gps = false;
      parar();
      return;
    }
    if (_gps == permitido) return;
    _gps = permitido;
    if (compartilhando) {
      _desde = _agora();
      reconectar();
    }
    if (_caminhada != null) notifyListeners();
  }

  /// Não abre outro GPS. Só recebe a leitura da navegação, depois dos
  /// carimbos e do SOS, sem mudar a frequência deles.
  void receber(Position ponto) {
    if (!compartilhando || !podeCompartilhar) return;
    final agora = _agora();
    final hora = ponto.timestamp;
    if (hora.isBefore(_desde!) ||
        hora.isAfter(agora) ||
        agora.difference(hora) > _idade ||
        (_proxima != null && hora.isBefore(_proxima!)) ||
        !ponto.latitude.isFinite ||
        ponto.latitude.abs() > 90 ||
        !ponto.longitude.isFinite ||
        ponto.longitude.abs() > 180 ||
        !ponto.accuracy.isFinite ||
        ponto.accuracy <= 0 ||
        ponto.accuracy > _pacote()!.limite / 2) {
      return;
    }

    _proxima = agora.add(_intervalo);
    _pendente = ItemDaFila(
      id: uuidV7(agora: agora),
      contaId: _sessao.credenciais!.contaId,
      tipo: TipoDeItem.posicao,
      registradoEm: hora,
      dados: {
        'walk_id': _adesao,
        'lat': ponto.latitude,
        'lon': ponto.longitude,
        'accuracy_m': ponto.accuracy,
      },
    );
    _recebida = false;
    _expurgo?.cancel();
    _expurgo = Timer(hora.add(_validade).difference(agora), _descartar);
    _agendar(Duration.zero);
    notifyListeners();
  }

  void _descartar() {
    _repeticao?.cancel();
    _expurgo?.cancel();
    _emEnvio = _pendente = null;
    _recebida = false;
    notifyListeners();
  }

  void reconectar() {
    if (_pendente != null && podeCompartilhar) {
      _agendar(_politica.naVoltaDoSinal());
    }
  }

  void _agendar(Duration espera) {
    _repeticao?.cancel();
    final minimo = _tentarApos?.difference(_agora()) ?? Duration.zero;
    _repeticao = Timer(espera < minimo ? minimo : espera, _enviar);
  }

  // Confere também antes de repetir pela rede: o sistema pode revogar o
  // acesso sem emitir uma nova leitura nem outro evento de ciclo de vida.
  static Future<bool> gpsPermitidoAgora() async {
    try {
      final permissao = await Geolocator.checkPermission();
      return (permissao == LocationPermission.always ||
              permissao == LocationPermission.whileInUse) &&
          await Geolocator.isLocationServiceEnabled();
    } on Exception {
      return false;
    }
  }

  ItemDaFila? _emEnvio;
  Future<void> _enviar() async {
    final item = _pendente;
    if (item == null || _emEnvio == item || !podeCompartilhar) return;
    bool autorizado() {
      final idade = _agora().difference(item.registradoEm);
      return _pendente == item &&
          item.contaId == _sessao.credenciais?.contaId &&
          podeCompartilhar &&
          !idade.isNegative &&
          idade < _validade;
    }

    if (!autorizado()) return _descartar();

    _emEnvio = item;
    try {
      late DateTime enviadoEm;
      final resposta = await _cliente.post(
        '/v1/outbox',
        corpo: {
          'items': [item.paraApi()],
        },
        autorizado: autorizado,
        revalidar: () async {
          final permitido = await gpsPermitidoAgora();
          if (!permitido && autorizado()) gps(false);
          enviadoEm = _agora();
          return permitido;
        },
      );
      if (_pendente != item) return;
      if (resposta['results']
          case [{'id': final String id, 'status': final String status}]
          when id == item.id) {
        if (status == 'accepted' || status == 'duplicate') {
          _falhas = 0;
          _proxima = enviadoEm.add(_intervalo);
          _pendente = null;
          _recebida = true;
          notifyListeners();
          return;
        }
        if (status == 'rejected') {
          // Uma recusa nunca vira histórico de posições no aparelho.
          parar();
          return;
        }
      }
      throw const SemResposta(MotivoSemResposta.respostaEstranha);
    } on FalhaDaApi catch (falha) {
      if (autorizado()) _adiar(falha);
    } finally {
      if (_emEnvio == item) _emEnvio = null;
    }
  }

  void _adiar(FalhaDaApi falha) {
    _falhas++;
    final espera = falha is ErroDaApi ? falha.esperarPor : null;
    var atraso = espera == null
        ? _politica.exponencial(_falhas)
        : _politica.comRetryAfter(espera);
    if (_falhas >= _falhasParaODisjuntor && atraso < _pausa) {
      atraso = _pausa;
    }
    _tentarApos = _agora().add(atraso);
    _agendar(atraso);
  }

  void parar() {
    final id = _adesao;
    if (id == null) return;
    _adesao = null;
    _proxima = _desde = _tentarApos = null;
    _falhas = 0;
    _descartar();
    if (_sessaoInicial == _sessao.geracao && _emFoco) {
      unawaited(_avisarFim(id));
    }
  }

  Future<void> _avisarFim(String id) async {
    try {
      await _cliente.post('/v1/walks/$id/end', corpo: const {});
    } on FalhaDaApi {
      // Sem sinal, vale o limite do servidor: 10 min desde a leitura.
    }
  }

  void encerrar() {
    parar();
    _caminhada = null;
    _sessaoInicial = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sessao.removeListener(_revalidar);
    _caminhada = _adesao = null;
    _emEnvio = _pendente = null;
    _expurgo?.cancel();
    _repeticao?.cancel();
    super.dispose();
  }
}
