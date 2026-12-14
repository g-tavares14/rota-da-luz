import 'dart:convert';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../api/cliente_api.dart';
import 'item_da_fila.dart';
import 'uuid_v7.dart';

typedef PedidoLocal = ({String id, String estado, bool baixado});

typedef Selo = ({String metodo, String estado, String? motivo});

/// A tabela `outbox` no SQLite do app (especificação da fila, seção 2).
///
/// Guarda os itens antes de qualquer envio: se o app fechar no meio, o item
/// continua aqui e vai de novo com o mesmo id.
class BancoDaFila {
  BancoDaFila._(this._db) {
    _db.execute(_criar);
    // Não há consentimento restaurável. Nenhuma posição legada (mesmo
    // recusada ou de outra conta) pode voltar a sair pela fila de carimbos.
    const antigas = "FROM outbox WHERE type = 'position'";
    if (_db.select('SELECT 1 $antigas LIMIT 1').isNotEmpty) {
      _db.execute('DELETE $antigas');
    }
  }

  /// Abre (ou cria) o banco no arquivo [caminho].
  factory BancoDaFila.abrir(String caminho) =>
      BancoDaFila._(sqlite3.open(caminho));

  /// Banco que some quando fecha. Serve para os testes.
  factory BancoDaFila.naMemoria() => BancoDaFila._(sqlite3.openInMemory());

  final Database _db;

  static const _criar = '''
    PRAGMA busy_timeout = 3000;
    PRAGMA secure_delete = ON;
    CREATE TABLE IF NOT EXISTS certificate_requests (
      id TEXT PRIMARY KEY,
      account_id TEXT NOT NULL UNIQUE,
      state TEXT NOT NULL DEFAULT 'pending',
      recorded_at INTEGER NOT NULL,
      pdf BLOB
    );
    CREATE TABLE IF NOT EXISTS passport (
      id TEXT PRIMARY KEY,
      account_id TEXT NOT NULL,
      point TEXT NOT NULL,
      provisional INTEGER NOT NULL,
      method TEXT NOT NULL,
      recorded_at INTEGER NOT NULL,
      state TEXT NOT NULL DEFAULT 'pending',
      UNIQUE(account_id, point, provisional)
    );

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
    CREATE TRIGGER IF NOT EXISTS certificate_sent AFTER DELETE ON outbox
    WHEN OLD.type='certificate_request' AND OLD.state='pending' BEGIN
      UPDATE certificate_requests SET state='received'
        WHERE id=OLD.id AND state='pending';
    END;
    CREATE TRIGGER IF NOT EXISTS certificate_failed AFTER UPDATE OF state ON outbox
    WHEN NEW.type='certificate_request' AND NEW.state='rejected' BEGIN
      UPDATE certificate_requests SET state='failed' WHERE id=NEW.id;
    END;
    CREATE TRIGGER IF NOT EXISTS passport_sent AFTER DELETE ON outbox
    WHEN OLD.type='stamp' AND OLD.state='pending' BEGIN
      UPDATE passport SET state='sent' WHERE id=OLD.id AND state='pending';
    END;
    CREATE TRIGGER IF NOT EXISTS passport_rejected AFTER UPDATE OF state ON outbox
    WHEN NEW.type='stamp' AND NEW.state='rejected' BEGIN
      UPDATE passport SET state='rejected' WHERE id=NEW.id;
    END;
  ''';

  /// Uma única transação disputa o ponto com a captura em segundo plano.
  bool carimbar(String conta, Json dados, DateTime quando) {
    final item = ItemDaFila(
      id: uuidV7(),
      contaId: conta,
      tipo: TipoDeItem.carimbo,
      dados: dados,
      registradoEm: quando,
    );
    _db.execute('BEGIN IMMEDIATE');
    try {
      final valores = [
        conta,
        dados['point'],
        dados['provisional'] == true ? 1 : 0,
      ];
      _db.execute(
        "DELETE FROM passport WHERE account_id=? AND point=? AND provisional=? AND state IN ('rejected','expired')",
        valores,
      );
      _db.execute(
        'INSERT INTO passport (id,account_id,point,provisional,method,recorded_at) VALUES (?,?,?,?,?,?) ON CONFLICT(account_id,point,provisional) DO NOTHING',
        [item.id, ...valores, dados['method'], quando.millisecondsSinceEpoch],
      );
      final novo = _db.updatedRows == 1;
      if (novo) {
        guardar(item);
        if (_db.updatedRows != 1) throw Exception('Falha ao gravar na fila');
      }
      _db.execute('COMMIT');
      return novo;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  Map<(String, bool), Selo> passaporte(String conta) => {
    for (final linha in _db.select(
      'SELECT p.point,p.provisional,p.method,p.state,o.error FROM passport p LEFT JOIN outbox o ON o.id=p.id WHERE p.account_id=?',
      [conta],
    ))
      (linha['point'] as String, linha['provisional'] == 1): (
        metodo: linha['method'] as String,
        motivo: linha['error'] as String?,
        estado: linha['state'] as String,
      ),
  };

  PedidoLocal? pedido(String conta) {
    final linha = _db.select(
      'SELECT id,state,pdf IS NOT NULL AS baixado FROM certificate_requests WHERE account_id=?',
      [conta],
    ).firstOrNull;
    return linha == null
        ? null
        : (
            id: linha['id'] as String,
            estado: linha['state'] as String,
            baixado: linha['baixado'] == 1,
          );
  }

  /// O pedido e o evento entram juntos. Nunca reaproveita uma recusa humana
  /// como falha de envio, nem duplica um pedido por toque repetido.
  void pedirCertificado(String conta, int versao, DateTime agora) {
    final item = ItemDaFila(
      id: uuidV7(agora: agora),
      contaId: conta,
      tipo: TipoDeItem.certificado,
      dados: {'route': 'rota-da-luz', 'version': versao},
      registradoEm: agora,
    );
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute(
        "INSERT INTO certificate_requests(id,account_id,recorded_at) VALUES(?,?,?) "
        "ON CONFLICT(account_id) DO UPDATE SET id=excluded.id,recorded_at=excluded.recorded_at,state='pending',pdf=NULL "
        "WHERE state='failed'",
        [item.id, conta, agora.millisecondsSinceEpoch],
      );
      if (_db.updatedRows == 1) {
        _guardar(item);
        if (_db.updatedRows != 1) throw Exception('Falha ao guardar pedido.');
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void atualizarPedido(String conta, String id, String estado) => _db.execute(
    "UPDATE certificate_requests SET state=? WHERE account_id=? AND id=? AND state IN ('received','in_review','approved')",
    [estado, conta, id],
  );

  /// A cópia validada substitui a anterior numa única escrita atômica.
  void guardarPdf(String conta, String id, Uint8List bytes) => _db.execute(
    "UPDATE certificate_requests SET pdf=? WHERE account_id=? AND id=? AND state='issued'",
    [bytes, conta, id],
  );

  Uint8List? pdf(String conta, String id) =>
      _db.select(
            "SELECT pdf FROM certificate_requests WHERE account_id=? AND id=? AND state='issued'",
            [conta, id],
          ).firstOrNull?['pdf']
          as Uint8List?;

  void limparPdfs({String? manter}) => _db.execute(
    'UPDATE certificate_requests SET pdf=NULL WHERE pdf IS NOT NULL AND account_id IS NOT ?',
    [manter],
  );

  /// A fila de posições existe só em memória. O certificado tem transação própria.
  void guardar(ItemDaFila item) {
    if (item.tipo == TipoDeItem.carimbo) _guardar(item);
  }

  void _guardar(ItemDaFila item) {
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

  /// Até [limite] itens prontos de [contaId], os mais novos primeiro.
  List<ItemDaFila> prontos({
    required String contaId,
    required DateTime agora,
    required int limite,
    bool certificados = false,
  }) {
    final linhas = _db.select(
      "SELECT * FROM outbox WHERE state = 'pending' AND account_id = ? "
      "AND (type = 'stamp' OR (type = 'certificate_request' AND ? = 1)) "
      'AND next_try_at <= ? '
      'ORDER BY priority, recorded_at DESC LIMIT ?',
      [contaId, certificados ? 1 : 0, agora.millisecondsSinceEpoch, limite],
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
    final args = [limite.millisecondsSinceEpoch];
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute(
        "UPDATE passport SET state='expired' WHERE state='pending' AND recorded_at < ?",
        args,
      );
      // Remover antes da fila: expiração não é recibo de entrega.
      _db.execute(
        'DELETE FROM certificate_requests WHERE recorded_at < ?',
        args,
      );
      _db.execute('DELETE FROM outbox WHERE recorded_at < ?', args);
      final total = _db.updatedRows;
      _db.execute('COMMIT');
      return total;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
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
