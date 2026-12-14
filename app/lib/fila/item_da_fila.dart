import '../api/cliente_api.dart';

/// O que pode ir pela fila de saída (especificação da fila, seção 1). O SOS
/// e o cadastro não vão por ela.
enum TipoDeItem {
  carimbo('stamp', 1),
  posicao('position', 2),
  certificado('certificate_request', 3);

  const TipoDeItem(this.valorNaApi, this.prioridade);

  /// O `type` do item em `POST /v1/outbox`.
  final String valorNaApi;

  /// Menor sai antes: carimbos antes de posições.
  final int prioridade;

  static TipoDeItem? ler(Object? valor) => switch (valor) {
    'stamp' => carimbo,
    'position' => posicao,
    'certificate_request' => certificado,
    _ => null,
  };
}

/// Um item guardado na fila, esperando para sair.
class ItemDaFila {
  const ItemDaFila({
    required this.id,
    required this.contaId,
    required this.tipo,
    required this.dados,
    required this.registradoEm,
    this.tentativas = 0,
  });

  /// UUID v7, que também é a chave de idempotência na API.
  final String id;

  /// A conta que criou o item. Só sai com ela dentro.
  final String contaId;

  final TipoDeItem tipo;

  /// O `data` do item, definido na especificação do tipo.
  final Json dados;

  /// Quando aconteceu, pelo relógio do celular.
  final DateTime registradoEm;

  /// Quantos lotes com este item já falharam.
  final int tentativas;

  /// O item como vai em `POST /v1/outbox`.
  Json paraApi() => {
    'id': id,
    'type': tipo.valorNaApi,
    'recorded_at': registradoEm.toUtc().toIso8601String(),
    'data': dados,
  };

  @override
  String toString() => 'ItemDaFila($id, ${tipo.name}, tentativas: $tentativas)';
}
