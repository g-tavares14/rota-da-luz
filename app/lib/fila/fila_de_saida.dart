import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/cliente_api.dart';
import '../api/falha_da_api.dart';
import '../sessao/cliente_da_sessao.dart';
import '../sessao/sessao.dart';
import 'banco_da_fila.dart';
import 'item_da_fila.dart';
import 'politica_de_repeticao.dart';
import 'uuid_v7.dart';

/// A fila de saída do app: guarda carimbos e posições e manda para a API em
/// lotes quando há sinal (especificação em `docs/fila-de-saida/`).
///
/// Nunca apaga um item por falta de sinal nem por falha da API (decisões
/// 0007 e 0013): só o que a API respondeu `accepted` ou `duplicate` sai, e o
/// `rejected` fica guardado sem sair mais.
class FilaDeSaida {
  FilaDeSaida({
    required this._banco,
    required this._cliente,
    required this._sessao,
    PoliticaDeRepeticao? politica,
    DateTime Function()? agora,
    Future<void> Function(Duration espera)? esperar,
  }) : _politica = politica ?? PoliticaDeRepeticao(),
       _agora = agora ?? DateTime.now,
       _esperar = esperar ?? Future<void>.delayed;

  final BancoDaFila _banco;
  final ClienteDaSessao _cliente;
  final Sessao _sessao;
  final PoliticaDeRepeticao _politica;
  final DateTime Function() _agora;
  final Future<void> Function(Duration espera) _esperar;

  /// Itens por pedido (decisão 0024).
  static const tamanhoDoLote = 200;

  /// Itens mais velhos que isto saem da fila (seção 6).
  static const validade = Duration(days: 30);

  /// Falhas passageiras seguidas que ligam o disjuntor.
  static const falhasParaODisjuntor = 3;

  /// Quanto tempo as posições ficam fora dos lotes com o disjuntor ligado.
  static const pausaDasPosicoes = Duration(minutes: 5);

  Future<void>? _envio;
  int _falhasSeguidas = 0;
  DateTime? _posicoesPausadasAte;

  /// Guarda um item novo da conta que está dentro e tenta mandar na hora.
  /// Devolve o id do item, ou `null` se não há ninguém dentro.
  ///
  /// O item é gravado antes do envio; o envio não espera a resposta da API
  /// para devolver.
  String? adicionar(TipoDeItem tipo, Json dados, {DateTime? registradoEm}) {
    final contaId = _sessao.credenciais?.contaId;
    if (contaId == null) return null;
    final agora = _agora();
    final item = ItemDaFila(
      id: uuidV7(agora: agora),
      contaId: contaId,
      tipo: tipo,
      dados: dados,
      registradoEm: registradoEm ?? agora,
    );
    _banco.guardar(item);
    unawaited(enviar());
    return item.id;
  }

  /// O sinal voltou ou o app veio para a frente: espera um tempo sorteado
  /// entre 0 e 120 s e manda o que está pronto (seção 3).
  Future<void> aoVoltarOSinal() async {
    await _esperar(_politica.naVoltaDoSinal());
    await enviar();
  }

  /// Manda os itens prontos, lote a lote, até a fila esvaziar, uma falha
  /// acontecer ou a sessão acabar. Só um envio roda por vez: quem chama
  /// durante um envio espera esse mesmo.
  Future<void> enviar() =>
      _envio ??= _enviarTudo().whenComplete(() => _envio = null);

  Future<void> _enviarTudo() async {
    _banco.apagarAntigos(_agora().subtract(validade));
    var limite = tamanhoDoLote;
    while (true) {
      final contaId = _sessao.credenciais?.contaId;
      if (contaId == null) return;
      final agora = _agora();
      final pausadas = _posicoesPausadasAte;
      final lote = _banco.prontos(
        contaId: contaId,
        agora: agora,
        limite: limite,
        semPosicoes: pausadas != null && agora.isBefore(pausadas),
      );
      if (lote.isEmpty) return;

      final Json resposta;
      try {
        resposta = await _cliente.post(
          '/v1/outbox',
          corpo: {
            'items': [for (final item in lote) item.paraApi()],
          },
        );
      } on ErroDaApi catch (erro) {
        if (erro.status == 413) {
          if (lote.length > 1) {
            // Lote grande demais: tenta com a metade.
            limite = (lote.length / 2).ceil();
            continue;
          }
          _banco.recusar(lote.single.id, erro.codigo);
          continue;
        }
        if (erro.status == 401) {
          // A sessão acabou ou não renovou: os itens esperam o próximo login
          // da mesma conta.
          return;
        }
        _adiar(lote, erro);
        return;
      } on FalhaDaApi catch (falha) {
        _adiar(lote, falha);
        return;
      }

      _falhasSeguidas = 0;
      _posicoesPausadasAte = null;
      if (!_tratarResultados(lote, resposta)) return;
    }
  }

  /// Aplica o resultado de cada item. Devolve `false` se algum item enviado
  /// ficou sem resultado: ele sai no próximo envio, para a fila não rodar
  /// sem parar com a mesma resposta.
  bool _tratarResultados(List<ItemDaFila> lote, Json resposta) {
    final resultados = <String, (String, String?)>{};
    if (resposta['results'] case final List<Object?> lista) {
      for (final resultado in lista) {
        if (resultado case {
          'id': final String id,
          'status': final String status,
        }) {
          final erro = resultado['error'];
          resultados[id] = (status, erro is String ? erro : null);
        }
      }
    }

    final chegaram = <String>[];
    var faltou = false;
    for (final item in lote) {
      switch (resultados[item.id]) {
        case ('accepted' || 'duplicate', _):
          chegaram.add(item.id);
        case ('rejected', final erro):
          _banco.recusar(item.id, erro ?? 'rejected');
        default:
          faltou = true;
      }
    }
    _banco.apagar(chegaram);
    return !faltou;
  }

  /// O lote não chegou: conta a tentativa e deixa para depois, com a espera
  /// do `Retry-After` ou a exponencial (seção 5).
  void _adiar(List<ItemDaFila> lote, FalhaDaApi falha) {
    final tentativa =
        lote.map((item) => item.tentativas).reduce((a, b) => a > b ? a : b) + 1;
    final retryAfter = falha is ErroDaApi ? falha.esperarPor : null;
    final espera = retryAfter != null
        ? _politica.comRetryAfter(retryAfter)
        : _politica.exponencial(tentativa);
    final agora = _agora();
    _banco.adiar(lote.map((item) => item.id), agora.add(espera));

    if (falha is ErroDaApi && !falha.passageira && falha.status != 429) {
      // Erro do app, não do sinal (ex.: invalid_batch): fica no log para
      // corrigir, e não conta para o disjuntor.
      debugPrint('Fila de saída: lote recusado (${falha.codigo}).');
      return;
    }
    _falhasSeguidas++;
    if (_falhasSeguidas >= falhasParaODisjuntor) {
      _posicoesPausadasAte = agora.add(pausaDasPosicoes);
    }
  }
}
