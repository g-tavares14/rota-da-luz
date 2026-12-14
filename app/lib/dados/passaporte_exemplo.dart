/// Dados de exemplo do passaporte, só para as telas visuais.
///
/// Os carimbos de verdade vêm da geofence e do banco local numa próxima
/// entrega. As cidades e a ordem são as da rota; datas, nome e código são
/// de exemplo, como no design.
library;

/// Situação de um carimbo no passaporte.
enum SituacaoDoCarimbo {
  /// Já carimbado (pelo GPS ou pelo QR).
  recebido,

  /// A próxima cidade da caminhada.
  proximo,

  /// Ainda falta chegar.
  falta,
}

/// Como o carimbo foi confirmado.
enum ConfirmacaoDoCarimbo { gps, qr }

class Carimbo {
  const Carimbo({
    required this.id,
    required this.cidade,
    this.rotuloNoSelo,
    required this.situacao,
    this.quando,
    this.confirmacao = ConfirmacaoDoCarimbo.gps,
    this.guardadoNoCelular = false,
    this.chegada = false,
  });

  /// Identificador usado no endereço da tela, ex.: "paraibuna".
  final String id;
  final String cidade;

  /// Nome quebrado para caber no selo, ex.: "Pindamo-\nnhangaba".
  final String? rotuloNoSelo;
  final SituacaoDoCarimbo situacao;
  final DateTime? quando;
  final ConfirmacaoDoCarimbo confirmacao;

  /// Carimbado, mas ainda não enviado para a associação (sem sinal).
  final bool guardadoNoCelular;

  /// A última cidade, onde a peregrinação termina.
  final bool chegada;

  bool get recebido => situacao == SituacaoDoCarimbo.recebido;

  Carimbo copyWith({
    SituacaoDoCarimbo? situacao,
    DateTime? quando,
    ConfirmacaoDoCarimbo? confirmacao,
    bool? guardadoNoCelular,
  }) {
    return Carimbo(
      id: id,
      cidade: cidade,
      rotuloNoSelo: rotuloNoSelo,
      situacao: situacao ?? this.situacao,
      quando: quando ?? this.quando,
      confirmacao: confirmacao ?? this.confirmacao,
      guardadoNoCelular: guardadoNoCelular ?? this.guardadoNoCelular,
      chegada: chegada,
    );
  }
}

/// Passaporte de exemplo: 4 de 9 carimbos, 2 ainda guardados no celular.
abstract final class PassaporteExemplo {
  static final carimbos = <Carimbo>[
    Carimbo(
      id: 'mogi-das-cruzes',
      cidade: 'Mogi das Cruzes',
      rotuloNoSelo: 'Mogi das\nCruzes',
      situacao: SituacaoDoCarimbo.recebido,
      quando: DateTime(2026, 11, 16, 7, 5),
    ),
    Carimbo(
      id: 'guararema',
      cidade: 'Guararema',
      situacao: SituacaoDoCarimbo.recebido,
      quando: DateTime(2026, 11, 16, 15, 20),
    ),
    Carimbo(
      id: 'santa-branca',
      cidade: 'Santa Branca',
      rotuloNoSelo: 'Santa\nBranca',
      situacao: SituacaoDoCarimbo.recebido,
      quando: DateTime(2026, 11, 17, 14, 10),
      guardadoNoCelular: true,
    ),
    Carimbo(
      id: 'paraibuna',
      cidade: 'Paraibuna',
      situacao: SituacaoDoCarimbo.recebido,
      quando: DateTime(2026, 11, 18, 16, 42),
      guardadoNoCelular: true,
    ),
    const Carimbo(
      id: 'redencao-da-serra',
      cidade: 'Redenção da Serra',
      rotuloNoSelo: 'Redenção\nda Serra',
      situacao: SituacaoDoCarimbo.proximo,
    ),
    const Carimbo(
      id: 'taubate',
      cidade: 'Taubaté',
      situacao: SituacaoDoCarimbo.falta,
    ),
    const Carimbo(
      id: 'pindamonhangaba',
      cidade: 'Pindamonhangaba',
      rotuloNoSelo: 'Pindamo-\nnhangaba',
      situacao: SituacaoDoCarimbo.falta,
    ),
    const Carimbo(
      id: 'roseira',
      cidade: 'Roseira',
      situacao: SituacaoDoCarimbo.falta,
    ),
    const Carimbo(
      id: 'aparecida',
      cidade: 'Aparecida',
      situacao: SituacaoDoCarimbo.falta,
      chegada: true,
    ),
  ];

  static int get recebidos => contarRecebidos(carimbos);
  static int get guardadosNoCelular =>
      carimbos.where((c) => c.guardadoNoCelular).length;

  static Carimbo? porId(String id) {
    for (final c in carimbos) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// O passaporte depois de receber o carimbo [id] agora (ex.: pelo QR).
  /// A cidade seguinte vira a próxima.
  static List<Carimbo> carimbar(
    String id, {
    required DateTime quando,
    ConfirmacaoDoCarimbo confirmacao = ConfirmacaoDoCarimbo.qr,
  }) {
    final lista = [...carimbos];
    final i = lista.indexWhere((c) => c.id == id);
    if (i < 0 || lista[i].recebido) return lista;
    lista[i] = lista[i].copyWith(
      situacao: SituacaoDoCarimbo.recebido,
      quando: quando,
      confirmacao: confirmacao,
      guardadoNoCelular: true,
    );
    final proximo = lista.indexWhere((c) => !c.recebido);
    for (var j = 0; j < lista.length; j++) {
      if (lista[j].recebido) continue;
      lista[j] = lista[j].copyWith(
        situacao: j == proximo
            ? SituacaoDoCarimbo.proximo
            : SituacaoDoCarimbo.falta,
      );
    }
    return lista;
  }

  // Certificado de exemplo (como no design).
  static const nomeDoPeregrino = 'Ana Paula Ribeiro';
  static const quilometros = 201;
  static const dias = 7;
  static final inicio = DateTime(2026, 11, 16);
  static final fim = DateTime(2026, 11, 22);
  static const codigoDoCertificado = 'EXEMPLO-001';
  static const enviadosNaChegada = 6;
}

/// Ensaio local da chegada: não usa a fila real, a conta ou o servidor.
/// Cada estado descreve só o que já aconteceu naquele ponto da simulação.
enum PedidoDeExemplo {
  chegada(
    'Você chegou a Aparecida!',
    'Experimente pedir o certificado sem sinal. '
        'Nada será salvo ou enviado nesta simulação.',
    'Pedir sem sinal',
  ),
  guardado(
    'Pedido guardado no celular',
    'Quando o sinal voltar, os carimbos vão primeiro. '
        'Não é preciso pedir de novo.',
    'Simular volta do sinal',
  ),
  recebido(
    'Pedido recebido',
    'A associação recebeu o pedido. '
        'O certificado ainda não foi liberado.',
    'Simular revisão',
  ),
  emRevisao(
    'Pedido em revisão',
    'A associação vai conferir o código digitado em Roseira. '
        'Nada é recusado automaticamente.',
    'Ver modelo',
  );

  const PedidoDeExemplo(this.titulo, this.aviso, this.acao);
  final String titulo;
  final String aviso;
  final String acao;

  PedidoDeExemplo? get proximo => switch (this) {
    chegada => guardado,
    guardado => recebido,
    recebido => emRevisao,
    emRevisao => null,
  };
}

int contarRecebidos(List<Carimbo> carimbos) =>
    carimbos.where((c) => c.recebido).length;

const _meses = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

String _doisDigitos(int n) => n.toString().padLeft(2, '0');

/// "16/11"
String diaEMes(DateTime d) => '${_doisDigitos(d.day)}/${_doisDigitos(d.month)}';

/// "22/11/2026"
String dataCompleta(DateTime d) => '${diaEMes(d)}/${d.year}';

/// "18 NOV 2026", como no carimbo.
String dataDoCarimbo(DateTime d) =>
    '${d.day} ${_meses[d.month - 1].substring(0, 3).toUpperCase()} ${d.year}';

/// "Hoje, 16:42" ou "18/11, 16:42".
String quandoFoi(DateTime d, {required DateTime agora}) {
  final hora = '${_doisDigitos(d.hour)}:${_doisDigitos(d.minute)}';
  final mesmoDia =
      d.year == agora.year && d.month == agora.month && d.day == agora.day;
  return mesmoDia ? 'Hoje, $hora' : '${diaEMes(d)}, $hora';
}

/// "de 16 a 22 de novembro de 2026" (ou com os dois meses, se mudar).
String periodo(DateTime inicio, DateTime fim) {
  final mesFim = '${_meses[fim.month - 1]} de ${fim.year}';
  if (inicio.year != fim.year) {
    return 'de ${inicio.day} de ${_meses[inicio.month - 1]} de ${inicio.year} '
        'a ${fim.day} de $mesFim';
  }
  if (inicio.month != fim.month) {
    return 'de ${inicio.day} de ${_meses[inicio.month - 1]} '
        'a ${fim.day} de $mesFim';
  }
  return 'de ${inicio.day} a ${fim.day} de $mesFim';
}
