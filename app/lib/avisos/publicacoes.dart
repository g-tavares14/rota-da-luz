import '../api/cliente_api.dart';
import '../offline/pacote.dart';

/// A identidade de uma etapa inclui as duas cidades, não só o número.
typedef _Trecho = (String, String);

typedef Publicacao = ({
  List<int> etapas,
  String tipo,
  String titulo,
  String mensagem,
  DateTime vencimento,
});

const _invalido = FormatException('Resposta de avisos inválida.');
final _uuid = RegExp(r'^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$');
final _comFuso = RegExp(
  r'^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d'
  r'(?:\.\d+)?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$',
);

DateTime _instante(String valor) {
  if (!_comFuso.hasMatch(valor)) throw _invalido;
  // DateTime.parse normalizaria datas impossíveis, como 31/02, para março.
  final dia = valor.substring(0, 10);
  if (!DateTime.parse('${dia}T00:00:00Z').toIso8601String().startsWith(dia)) {
    throw _invalido;
  }
  return DateTime.parse(valor);
}

String _texto(String valor, int limite) {
  final limpo = valor.trim();
  if (limpo.isEmpty || limpo.contains('\x00') || limpo.runes.length > limite) {
    throw _invalido;
  }
  return limpo;
}

Publicacao _publicacao(Json aviso, Set<String> ids, Map<int, _Trecho> trechos) {
  final id = (aviso['id'] as String).toLowerCase();
  final etapas = List<int>.from(aviso['stages'] as List<Object?>);
  final tipo = aviso['kind'] as String;
  const tipos = {'weather', 'closure', 'detour', 'general'};
  final inicio = _instante(aviso['published_at'] as String);
  final fim = _instante(aviso['expires_at'] as String);
  if (aviso.length != 7 ||
      !_uuid.hasMatch(id) ||
      id == '00000000-0000-0000-0000-000000000000' ||
      !ids.add(id) ||
      !tipos.contains(tipo) ||
      etapas.isEmpty ||
      etapas.toSet().length != etapas.length ||
      !etapas.every(trechos.containsKey) ||
      !fim.isAfter(inicio) ||
      fim.difference(inicio) > const Duration(days: 7)) {
    throw _invalido;
  }
  return (
    etapas: etapas,
    tipo: tipo,
    titulo: _texto(aviso['title'] as String, 80),
    mensagem: _texto(aviso['message'] as String, 160),
    vencimento: fim,
  );
}

/// Uma leitura inteira do endpoint público, inclusive se a lista estiver vazia.
class Publicacoes {
  Publicacoes._(this.versao, this._trechos, this.itens, this.consulta);

  final int versao;
  final Map<int, _Trecho> _trechos;
  final List<Publicacao> itens;
  final DateTime consulta;

  factory Publicacoes.ler(Object? dados, DateTime consulta) {
    try {
      final json = dados as Json;
      final versao = json['route_version'] as int;
      final etapas = json['stages'] as List<Object?>;
      final avisos = json['notices'] as List<Object?>;
      if (json.length != 3 || versao < 1 || etapas.isEmpty) throw _invalido;
      final trechos = <int, _Trecho>{};
      for (final etapa in etapas.cast<Json>()) {
        final numero = etapa['number'] as int;
        final origem = etapa['start_town'] as String;
        final destino = etapa['end_town'] as String;
        if (etapa.length != 3 ||
            numero != trechos.length + 1 ||
            origem.trim().isEmpty ||
            destino.trim().isEmpty) {
          throw _invalido;
        }
        trechos[numero] = (origem, destino);
      }
      final ids = <String>{};
      final itens = [
        for (final aviso in avisos.cast<Json>())
          _publicacao(aviso, ids, trechos),
      ];
      return Publicacoes._(versao, trechos, itens, consulta);
    } on TypeError {
      throw _invalido;
    }
  }

  bool _corresponde(EtapaLocal e) =>
      _trechos[e.numero] == (e.origem, e.destino);

  bool diverge(Pacote pacote) =>
      versao != pacote.versao ||
      _trechos.length != pacote.etapas.length ||
      !pacote.etapas.every(_corresponde);

  // Uma alteração de apoio ou de raio pode mudar a versão sem mudar o
  // trecho. Já a troca de UMA etapa do aviso invalida a publicação inteira.
  Iterable<Publicacao> ativos(Pacote pacote, DateTime agora) => itens.where(
    (a) =>
        a.vencimento.isAfter(agora) &&
        a.etapas.every(
          (n) =>
              n <= pacote.etapas.length && _corresponde(pacote.etapas[n - 1]),
        ),
  );
}
