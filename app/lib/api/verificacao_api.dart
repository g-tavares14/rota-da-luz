import '../sessao/credenciais.dart';
import 'cliente_api.dart';
import 'falha_da_api.dart';

/// Por onde o código de entrada chega.
enum CanalDeVerificacao {
  sms('sms'),
  email('email');

  const CanalDeVerificacao(this.valorNaApi);

  final String valorNaApi;

  static CanalDeVerificacao? ler(Object? valor) => switch (valor) {
    'sms' => sms,
    'email' => email,
    _ => null,
  };
}

/// Intervalo mínimo entre dois pedidos de código para o mesmo destino
/// (seção 3.4 da especificação da verificação).
const intervaloDeReenvio = Duration(seconds: 60);

/// Quanto falta até [reenviarEm] (o `resend_at` da API), de zero até
/// [intervaloDeReenvio].
///
/// A conta usa o relógio do celular, que pode estar errado. O limite de
/// [intervaloDeReenvio] evita um relógio atrasado mostrar uma espera maior
/// do que a da API. Com o relógio adiantado a espera sai menor, e a API
/// responde `resend_too_soon` com o tempo certo na mensagem.
///
/// Arredonda para cima em segundos para não mostrar 0:59 logo depois do
/// pedido.
Duration esperaAte(DateTime reenviarEm, {DateTime? agora}) {
  final diferenca = reenviarEm.difference(agora ?? DateTime.now());
  if (diferenca <= Duration.zero) return Duration.zero;
  if (diferenca >= intervaloDeReenvio) return intervaloDeReenvio;
  return Duration(seconds: (diferenca.inMilliseconds / 1000).ceil());
}

/// Resposta de `POST /v1/verifications`: um código foi enviado para o destino.
class VerificacaoEnviada {
  const VerificacaoEnviada({
    required this.id,
    required this.canal,
    required this.destinoMascarado,
    required this.expiraEm,
    required this.reenviarEm,
  });

  final String id;
  final CanalDeVerificacao canal;

  /// Destino escondido devolvido pela API, ex.: "(12) 9****-4567" ou
  /// "a***@email.com".
  final String destinoMascarado;
  final DateTime expiraEm;
  final DateTime reenviarEm;

  /// Quanto tempo falta até liberar o "Reenviar código". Veja [esperaAte].
  Duration esperaParaReenviar({DateTime? agora}) =>
      esperaAte(reenviarEm, agora: agora);

  /// Lê o JSON da API. Devolve `null` se faltar algum campo ou vier errado.
  static VerificacaoEnviada? ler(Json corpo) {
    final id = corpo['id'];
    final canal = CanalDeVerificacao.ler(corpo['channel']);
    final destinoMascarado = corpo['masked_destination'];
    final expiraEm = _lerData(corpo['expires_at']);
    final reenviarEm = _lerData(corpo['resend_at']);
    if (id is! String ||
        id.isEmpty ||
        canal == null ||
        destinoMascarado is! String ||
        destinoMascarado.isEmpty ||
        expiraEm == null ||
        reenviarEm == null) {
      return null;
    }
    return VerificacaoEnviada(
      id: id,
      canal: canal,
      destinoMascarado: destinoMascarado,
      expiraEm: expiraEm,
      reenviarEm: reenviarEm,
    );
  }

  static DateTime? _lerData(Object? valor) =>
      valor is String ? DateTime.tryParse(valor) : null;
}

/// Pedidos de verificação por código na API: pedir o código
/// (`POST /v1/verifications`) e confirmar
/// (`POST /v1/verifications/{id}/confirmation`).
class VerificacaoApi {
  VerificacaoApi(this._api);

  final ClienteApi _api;

  /// Pede (ou reenvia) um código de entrada no app por SMS ou e-mail.
  Future<VerificacaoEnviada> pedirCodigo({
    required CanalDeVerificacao canal,
    required String destino,
  }) async {
    final resposta = await _api.post(
      '/v1/verifications',
      corpo: {
        'channel': canal.valorNaApi,
        'destination': destino,
        'purpose': 'app_login',
      },
    );
    final enviada = VerificacaoEnviada.ler(resposta);
    if (enviada == null) {
      throw const SemResposta(MotivoSemResposta.respostaEstranha);
    }
    return enviada;
  }

  /// Confere o [codigo] da verificação [verificacaoId]. Certo, a API abre a
  /// sessão do app e devolve as [Credenciais]. Errado, vencido ou bloqueado
  /// vira [ErroDaApi] (seção 5 da especificação da verificação).
  Future<Credenciais> confirmarCodigo({
    required String verificacaoId,
    required String codigo,
  }) async {
    final resposta = await _api.post(
      '/v1/verifications/${Uri.encodeComponent(verificacaoId)}/confirmation',
      corpo: {'code': codigo},
    );
    final credenciais = Credenciais.ler(resposta);
    if (credenciais == null) {
      throw const SemResposta(MotivoSemResposta.respostaEstranha);
    }
    return credenciais;
  }
}
