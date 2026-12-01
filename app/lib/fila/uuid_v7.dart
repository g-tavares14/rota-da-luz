import 'dart:math';
import 'dart:typed_data';

/// Gera um UUID v7 (RFC 9562): os primeiros 48 bits são o instante em
/// milissegundos e o resto é aleatório. Ids criados depois ficam depois na
/// ordem do texto, o que ajuda o índice na API.
///
/// [agora] e [aleatorio] existem para os testes; no app, ficam os padrões.
String uuidV7({DateTime? agora, Random? aleatorio}) {
  final sorteio = aleatorio ?? _seguro;
  final ms = (agora ?? DateTime.now()).millisecondsSinceEpoch;
  final bytes = Uint8List(16);
  for (var i = 0; i < 6; i++) {
    bytes[i] = (ms >> (8 * (5 - i))) & 0xff;
  }
  for (var i = 6; i < 16; i++) {
    bytes[i] = sorteio.nextInt(256);
  }
  bytes[6] = 0x70 | (bytes[6] & 0x0f); // versão 7
  bytes[8] = 0x80 | (bytes[8] & 0x3f); // variante RFC
  final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
  return '${hex.sublist(0, 4).join()}-${hex.sublist(4, 6).join()}-'
      '${hex.sublist(6, 8).join()}-${hex.sublist(8, 10).join()}-'
      '${hex.sublist(10).join()}';
}

final _seguro = Random.secure();
