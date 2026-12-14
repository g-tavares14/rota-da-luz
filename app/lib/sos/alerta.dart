import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../api/cliente_api.dart';
import '../api/falha_da_api.dart';
import '../sessao/cliente_da_sessao.dart';
import '../sessao/cofre.dart';
import '../sessao/sessao.dart';
import 'pedido.dart';

/// Pendência prioritária fora da fila de carimbos e posições.
class AlertaSos extends ChangeNotifier {
  AlertaSos(
    this.sessao,
    this.cliente, {
    Cofre? cofre,
    this.idDaCaminhada,
    DateTime Function()? agora,
    String telefone = const String.fromEnvironment('SOS_ASSOCIACAO'),
  }) : _cofre = cofre ?? CofreSeguro(),
       _agora = agora ?? DateTime.now,
       associacao = celularValido(telefone),
       _conta = sessao.credenciais?.contaId {
    sessao.addListener(_mudou);
  }

  final Sessao sessao;
  final ClienteDaSessao cliente;
  final String? associacao;
  final String? Function(String conta)? idDaCaminhada;
  final Cofre _cofre;
  final DateTime Function() _agora;
  static const _chave = 'sos_pendente';
  static const _limite = Duration(seconds: 5);
  String? _conta;
  PedidoSos? _pedido;
  // O vínculo é tão efêmero quanto a adesão. Nunca vai para o cofre,
  // para o SMS ou para um pedido criado antes da autorização.
  String? _adesaoOriginal;
  PedidoSos? get pedido => _pedido;
  Position? _gps;
  int? bateria;
  bool enviando = false;
  bool expirou = false;
  bool desatualizado = false;
  String? estado, avisoContato;
  bool get registrado => estado != null;
  bool get pendente =>
      _pedido != null && !registrado && !expirou && _conta != null;
  bool _fechado = false;
  Timer? _prazo;
  Future<void> _gravacao = Future.value();
  bool _consultando = false;

  String? get contato {
    final perfil = sessao.perfil;
    if (_conta == null || perfil == null || perfil.contaId != _conta) {
      return null;
    }
    return celularValido(perfil.contatoCelular);
  }

  Json? get posicao {
    final agora = _agora();
    final leitura = leituraValida(_gps, agora);
    final salva = _pedido?.posicao;
    if (leitura != null || salva == null) return leitura;
    final hora = DateTime.parse(salva['recorded_at']! as String);
    return hora.isAfter(agora) || agora.difference(hora) > validadeSos
        ? null
        : salva;
  }

  String get local => descricaoPosicao(posicao, _agora());
  String get mensagem =>
      'SOS Rota da Luz. Preciso de ajuda. Ref. ${_pedido!.id}.\n$local';

  void receber(Position leitura) {
    if (_fechado ||
        leituraValida(leitura, _agora()) == null ||
        (_gps != null && leitura.timestamp.isBefore(_gps!.timestamp))) {
      return;
    }
    _gps = leitura;
    notifyListeners();
  }

  void _mudou() {
    final conta = sessao.credenciais?.contaId;
    if (conta != _conta) {
      _conta = conta;
      _gps = null;
      limpar();
    } else {
      notifyListeners();
    }
  }

  void _guardar(PedidoSos? pedido) {
    _gravacao = _gravacao.then((_) async {
      try {
        if (pedido == null) {
          await _cofre.apagar(_chave);
        } else if (identical(pedido, _pedido) && pendente) {
          await _cofre.gravar(_chave, pedido.guardar());
        }
      } on Exception {
        // Sem armazenamento, o alerta ainda pode seguir imediatamente.
      }
    });
  }

  Future<void> restaurar() async {
    if (_pedido != null) return;
    final conta = _conta;
    try {
      final texto = await _cofre.ler(_chave);
      if (_fechado || _pedido != null || _conta != conta || texto == null) {
        return;
      }
      final salvo = conta == null
          ? null
          : PedidoSos.restaurar(texto, conta, _agora());
      if (salvo == null) {
        _guardar(null);
        return;
      }
      _pedido = salvo;
      _agendar(salvo);
      await tentar();
    } on FormatException {
      _guardar(null);
    } on Exception {
      // A indisponibilidade do cofre não pode bloquear a tela.
    }
  }

  void _agendar(PedidoSos atual) {
    _prazo?.cancel();
    _prazo = Timer(atual.hora.add(validadeSos).difference(_agora()), () {
      if (!_fechado && _pedido == atual && !registrado) {
        expirou = true;
        _guardar(null);
        notifyListeners();
      }
    });
  }

  String? _adesaoAtiva() {
    final conta = _conta;
    try {
      return conta == null ? null : idDaCaminhada?.call(conta);
    } catch (_) {
      // O vínculo é opcional: nunca pode impedir o socorro.
      return null;
    }
  }

  Future<void> pedir() async {
    if (_fechado || _pedido != null) return;
    final novo = PedidoSos.criar(_conta, _agora(), _gps, bateria);
    _adesaoOriginal = _adesaoAtiva();
    _pedido = novo;
    _agendar(novo);
    if (_conta == null) {
      notifyListeners();
      return;
    }
    _guardar(novo);
    await tentar();
  }

  Future<void> tentar() async {
    if (_fechado || enviando || !pendente) return;
    final atual = _pedido!;
    if (_agora().difference(atual.hora) >= validadeSos) {
      expirou = true;
      _guardar(null);
      notifyListeners();
      return;
    }
    enviando = true;
    notifyListeners();
    try {
      final corpo = atual.corpo;
      final adesao = _adesaoOriginal;
      if (adesao != null && adesao == _adesaoAtiva()) {
        corpo['walk_id'] = adesao;
      }
      final resposta = await cliente
          .sos(atual.conta!, corpo: corpo)
          .timeout(_limite);
      if (_fechado || _pedido != atual) return;
      if (_confirmar(atual, resposta)) {
        _prazo?.cancel();
        _guardar(null);
      }
    } on Exception {
      // A interface oferece o SMS. Uma resposta perdida pode ter sido gravada.
    } finally {
      if (!_fechado && _pedido == atual) {
        enviando = false;
        notifyListeners();
      }
    }
  }

  bool _confirmar(PedidoSos atual, Json resposta) {
    if (resposta case {
      'id': final String id,
      'status': final String status,
      'received_at': final String recebido,
      'contact_status': final String aviso,
    }) {
      if (id == atual.id &&
          const {'open', 'acknowledged', 'closed'}.contains(status) &&
          DateTime.tryParse(recebido) != null) {
        estado = status;
        avisoContato = aviso;
        expirou = false;
        return true;
      }
    }
    return false;
  }

  /// Executado somente enquanto a tela está em primeiro plano.
  Future<void> atualizar() async {
    if (_fechado || !registrado || estado == 'closed' || _consultando) return;
    final atual = _pedido!;
    _consultando = true;
    try {
      final resposta = await cliente
          .sos(atual.conta!, id: atual.id)
          .timeout(_limite);
      if (_fechado || _pedido != atual) return;
      desatualizado = !_confirmar(atual, resposta);
      final leitura = leituraValida(_gps, _agora());
      if (!desatualizado && estado != 'closed' && leitura != null) {
        await cliente
            .sos(
              atual.conta!,
              id: atual.id,
              corpo: {'position': leitura, 'battery_pct': bateria},
            )
            .timeout(_limite);
      }
    } on Exception catch (e) {
      if (!_fechado && _pedido == atual) {
        if (e is ErroDaApi && e.status == 409) {
          estado = 'closed';
        } else {
          desatualizado = true;
        }
      }
    } finally {
      _consultando = false;
      if (!_fechado && _pedido == atual) notifyListeners();
    }
  }

  void limpar() {
    _prazo?.cancel();
    _pedido = null;
    _adesaoOriginal = null;
    estado = null;
    avisoContato = null;
    enviando = false;
    expirou = false;
    desatualizado = false;
    _guardar(null);
    notifyListeners();
  }

  @override
  void dispose() {
    _fechado = true;
    sessao.removeListener(_mudou);
    _prazo?.cancel();
    super.dispose();
  }
}
