import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../api/cliente_api.dart';
import 'item_da_fila.dart';

/// A tabela `outbox` no SQLite do app (especificação da fila, seção 2).
///
/// Guarda os itens antes de qualquer envio: se o app fechar no meio, o item
/// continua aqui e vai de novo com o mesmo id.
class BancoDaFila {
  BancoDaFila._(this._db) {
    _db.execute(_criar);
  }

  /// Abre (ou cria) o banco no arquivo [caminho].
  factory BancoDaFila.abrir(String caminho) =>
      BancoDaFila._(sqlite3.open(caminho));

  /// Banco que some quando fecha. Serve para os testes.
  factory BancoDaFila.naMemoria() => BancoDaFila._(sqlite3.openInMemory());

  final Database _db;

  static const _criar = '''
    CREATE TABLE IF NOT EXISTS outbox (
      id TEXT PRIMARY KEY,
      account_id TEXT NOT NULL,
      type TEXT NOT NULL,
      priority INTEGER NOT NULL,
      data TEXT NOT NULL,
      recorded_at INTEGER NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0,
      next_try_at INTEGER NOT NULL DEFAULT 0,
      state TEXT NOT NULL DEFAULT 'pending',
      error TEXT
    );
    CREATE INDEX IF NOT EXISTS outbox_ready
      ON outbox (state, account_id, priority, next_try_at);
  ''';

  /// Grava [item] como `pending`. Um id que já está na fila é ignorado.
  void guardar(ItemDaFila item) {
    _db.execute(
      'INSERT OR IGNORE INTO outbox '
      '(id, account_id, type, priority, data, recorded_at, attempts) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        item.id,
        item.contaId,
        item.tipo.valorNaApi,
        item.tipo.prioridade,
        jsonEncode(item.dados),
        item.registradoEm.toUtc().millisecondsSinceEpoch,
        item.tentativas,
      ],
    );
  }

  /// Até [limite] itens de [contaId] prontos em [agora]: carimbos antes de
  /// posições e, dentro de cada tipo, os mais novos primeiro. Com
  /// [semPosicoes], só carimbos (disjuntor, seção 5).
  List<ItemDaFila> prontos({
    required String contaId,
    required DateTime agora,
    required int limite,
    bool semPosicoes = false,
  }) {
    final linhas = _db.select(
      "SELECT * FROM outbox WHERE state = 'pending' AND account_id = ? "
      '${semPosicoes ? 'AND priority = ${TipoDeItem.carimbo.prioridade} ' : ''}'
      'AND next_try_at <= ? '
      'ORDER BY priority, recorded_at DESC LIMIT ?',
      [contaId, agora.millisecondsSinceEpoch, limite],
    );
    return [for (final linha in linhas) ?_ler(linha)];
  }

  /// Apaga os itens que chegaram à API.
  void apagar(Iterable<String> ids) => _emLote(
    ids,
    (id) => _db.execute('DELETE FROM outbox WHERE id = ?', [id]),
  );

  /// Marca o item como recusado pela API: não sai mais.
  void recusar(String id, String erro) => _db.execute(
    "UPDATE outbox SET state = 'rejected', error = ? WHERE id = ?",
    [erro, id],
  );

  /// Conta mais uma tentativa nos [ids] e deixa para depois de [proxima].
  void adiar(Iterable<String> ids, DateTime proxima) => _emLote(
    ids,
    (id) => _db.execute(
      'UPDATE outbox SET attempts = attempts + 1, next_try_at = ? '
      'WHERE id = ?',
      [proxima.millisecondsSinceEpoch, id],
    ),
  );

  /// Apaga os itens registrados antes de [limite], enviados ou não (seção
  /// 6). Devolve quantos saíram.
  int apagarAntigos(DateTime limite) {
    _db.execute('DELETE FROM outbox WHERE recorded_at < ?', [
      limite.millisecondsSinceEpoch,
    ]);
    return _db.updatedRows;
  }

  /// Quantos itens há no estado [estado] (`pending` ou `rejected`).
  int contar({String estado = 'pending'}) =>
      _db.select('SELECT count(*) AS n FROM outbox WHERE state = ?', [
            estado,
          ]).first['n']
          as int;

  /// O erro da API guardado para o item [id], se ele foi recusado.
  String? erroDe(String id) =>
      _db.select('SELECT error FROM outbox WHERE id = ?', [
            id,
          ]).firstOrNull?['error']
          as String?;

  void fechar() => _db.close();

  void _emLote(Iterable<String> ids, void Function(String id) fazer) {
    _db.execute('BEGIN');
    try {
      ids.forEach(fazer);
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Lê uma linha. Uma linha que não dá para ler (tipo desconhecido, JSON
  /// estragado) fica de fora em vez de travar a fila.
  static ItemDaFila? _ler(Row linha) {
    final tipo = TipoDeItem.ler(linha['type']);
    final Object? dados;
    try {
      dados = jsonDecode(linha['data'] as String);
    } on FormatException {
      return null;
    }
    if (tipo == null || dados is! Json) return null;
    return ItemDaFila(
      id: linha['id'] as String,
      contaId: linha['account_id'] as String,
      tipo: tipo,
      dados: dados,
      registradoEm: DateTime.fromMillisecondsSinceEpoch(
        linha['recorded_at'] as int,
        isUtc: true,
      ),
      tentativas: linha['attempts'] as int,
    );
  }
}
