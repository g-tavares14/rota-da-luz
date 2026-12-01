/// Por que um pedido à API não deu certo.
///
/// São só dois casos: a API respondeu com um erro ([ErroDaApi]) ou a
/// resposta dela não chegou ([SemResposta]). O `toString` nunca mostra o
/// que a pessoa digitou nem a mensagem da API, para poder ir ao log.
sealed class FalhaDaApi implements Exception {
  const FalhaDaApi();

  /// Texto pronto para a tela.
  String get mensagem;

  /// Se vale tentar de novo depois, sem mudar nada: sem rede, tempo esgotado
  /// ou servidor com problema (5xx). Uma falha passageira nunca apaga dados
  /// nem tira a pessoa da conta (decisão 0013).
  bool get passageira;
}

/// A API respondeu com um erro: `{"error": "...", "message": "..."}`.
final class ErroDaApi extends FalhaDaApi {
  const ErroDaApi({
    required this.status,
    required this.codigo,
    required this.mensagem,
    this.campos = const {},
    this.reenviarEm,
    this.tentarEm,
    this.tentativasRestantes,
    this.esperarPor,
  });

  /// Status HTTP, de 400 para cima.
  final int status;

  /// O `error` da API, ex.: "wrong_code". É por ele que o app decide o que
  /// fazer; a [mensagem] é só para mostrar.
  final String codigo;

  @override
  final String mensagem;

  /// Uma mensagem para cada campo errado do cadastro (`fields`), pelo nome
  /// do campo na API, ex.: "emergency_contact.phone".
  final Map<String, String> campos;

  /// Quando dá para pedir outro código (`resend_at`).
  final DateTime? reenviarEm;

  /// Quando dá para tentar de novo depois do limite (`retry_at`).
  final DateTime? tentarEm;

  /// Quantas vezes ainda dá para errar o código (`attempts_remaining`).
  final int? tentativasRestantes;

  /// Quanto tempo esperar antes de tentar de novo, vindo do cabeçalho HTTP
  /// `Retry-After` (ex.: `503 overloaded` ou `429`).
  final Duration? esperarPor;

  @override
  bool get passageira => status >= 500;

  /// Lê o corpo de uma resposta de erro, já decodificado do JSON. Devolve
  /// `null` se não é um erro da API: pode ser a página de um proxy ou do
  /// login de um Wi-Fi. Os campos extras que vierem errados ficam de fora.
  static ErroDaApi? ler(int status, Object? corpo, {String? retryAfter}) {
    if (corpo
        case {'error': final String codigo, 'message': final String mensagem}
        when status >= 400 && codigo.isNotEmpty && mensagem.isNotEmpty) {
      final campos = corpo['fields'];
      final tentativas = corpo['attempts_remaining'];
      return ErroDaApi(
        status: status,
        codigo: codigo,
        mensagem: mensagem,
        campos: {
          if (campos is Map<String, Object?>)
            for (final MapEntry(:key, :value) in campos.entries)
              if (value is String) key: value,
        },
        reenviarEm: _data(corpo['resend_at']),
        tentarEm: _data(corpo['retry_at']),
        tentativasRestantes: tentativas is int ? tentativas : null,
        esperarPor: _espera(retryAfter),
      );
    }
    return null;
  }

  static DateTime? _data(Object? valor) =>
      valor is String ? DateTime.tryParse(valor) : null;

  static Duration? _espera(String? cabecalho) {
    if (cabecalho == null) return null;
    final segundos = int.tryParse(cabecalho.trim());
    if (segundos == null || segundos <= 0) return null;
    return Duration(seconds: segundos);
  }

  @override
  String toString() => 'ErroDaApi($status $codigo)';
}

/// A resposta da API não chegou. O pedido pode ter sido atendido mesmo
/// assim: a conexão pode ter caído só na volta.
final class SemResposta extends FalhaDaApi {
  const SemResposta(this.motivo);

  final MotivoSemResposta motivo;

  @override
  String get mensagem => motivo.mensagem;

  @override
  bool get passageira => true;

  @override
  String toString() => 'SemResposta(${motivo.name})';
}

/// O que impediu a resposta da API de chegar.
enum MotivoSemResposta {
  /// Sem internet, servidor fora do ar ou conexão segura recusada.
  semConexao('Sem internet agora. Tente de novo quando tiver sinal.'),

  /// A resposta demorou demais, comum com sinal fraco.
  tempoEsgotado('O sinal está fraco. Tente de novo daqui a pouco.'),

  /// Veio uma resposta que não é da API: de um proxy com o servidor fora do
  /// ar ou da página de login de um Wi-Fi.
  respostaEstranha(
    'Não conseguimos falar com a Rota da Luz. '
    'Confira a internet e tente de novo.',
  );

  const MotivoSemResposta(this.mensagem);
  final String mensagem;
}
