/// Dados de exemplo das telas da caminhada, iguais aos do design.
///
/// Só para as telas visuais: quando o app ler o GPX oficial e a posição do
/// GPS, estes valores saem daqui. As distâncias por etapa ainda não são as
/// oficiais da associação.
library;

/// Situação de uma etapa para o peregrino.
enum SituacaoDaEtapa { feita, hoje, futura }

class Etapa {
  const Etapa({
    required this.numero,
    required this.origem,
    required this.destino,
    required this.km,
    required this.situacao,
    this.detalhe,
  });

  final int numero;
  final String origem;
  final String destino;
  final int km;
  final SituacaoDaEtapa situacao;

  /// Complemento da linha de baixo, ex.: "feita em 16/11", "etapa longa".
  final String? detalhe;
}

const etapasDeExemplo = <Etapa>[
  Etapa(
    numero: 1,
    origem: 'Mogi das Cruzes',
    destino: 'Guararema',
    km: 31,
    situacao: SituacaoDaEtapa.feita,
    detalhe: 'feita em 16/11',
  ),
  Etapa(
    numero: 2,
    origem: 'Guararema',
    destino: 'Santa Branca',
    km: 26,
    situacao: SituacaoDaEtapa.feita,
    detalhe: 'feita em 17/11',
  ),
  Etapa(
    numero: 3,
    origem: 'Santa Branca',
    destino: 'Paraibuna',
    km: 30,
    situacao: SituacaoDaEtapa.feita,
    detalhe: 'feita em 18/11',
  ),
  Etapa(
    numero: 4,
    origem: 'Paraibuna',
    destino: 'Redenção da Serra',
    km: 27,
    situacao: SituacaoDaEtapa.hoje,
    detalhe: 'hoje · 54% feito',
  ),
  Etapa(
    numero: 5,
    origem: 'Redenção da Serra',
    destino: 'Taubaté',
    km: 33,
    situacao: SituacaoDaEtapa.futura,
    detalhe: 'etapa longa',
  ),
  Etapa(
    numero: 6,
    origem: 'Taubaté',
    destino: 'Pindamonhangaba',
    km: 24,
    situacao: SituacaoDaEtapa.futura,
  ),
  Etapa(
    numero: 7,
    origem: 'Pindamonhangaba',
    destino: 'Aparecida',
    km: 30,
    situacao: SituacaoDaEtapa.futura,
    detalhe: 'passa por Roseira',
  ),
];

/// Tipo de ponto pelo caminho. Define o ícone.
enum TipoDePonto { agua, comida, pouso, apoio, perigo, carimbo }

/// Um ponto de apoio perto do peregrino, como no cartão "Água · 1,2 km".
class PontoDeApoio {
  const PontoDeApoio({
    required this.tipo,
    required this.titulo,
    required this.descricao,
    required this.distanciaKm,
  });

  final TipoDePonto tipo;
  final String titulo;
  final String descricao;
  final double distanciaKm;
}

/// Um alerta do trecho, ex.: "Trecho de rodovia em 2,3 km".
class AlertaDoTrecho {
  const AlertaDoTrecho({required this.titulo, required this.texto});

  final String titulo;
  final String texto;
}

/// Tudo o que a aba Caminho mostra num momento da caminhada.
class MomentoDaCaminhada {
  const MomentoDaCaminhada({
    required this.etapa,
    required this.totalDeEtapas,
    required this.proximoPonto,
    required this.faltaKm,
    required this.tempoEstimado,
    required this.chegada,
    required this.feitoKm,
    required this.pontos,
    required this.alerta,
  });

  final Etapa etapa;
  final int totalDeEtapas;
  final String proximoPonto;
  final double faltaKm;

  /// Ex.: "≈ 3 h a pé".
  final String tempoEstimado;

  /// Ex.: "~15:40".
  final String chegada;
  final double feitoKm;
  final List<PontoDeApoio> pontos;
  final AlertaDoTrecho alerta;

  double get progresso => (feitoKm / etapa.km).clamp(0, 1);
}

/// De dia, no meio da etapa 4 (tela "Caminho" do design).
final caminhadaDeDia = MomentoDaCaminhada(
  etapa: etapasDeExemplo[3],
  totalDeEtapas: etapasDeExemplo.length,
  proximoPonto: 'Redenção da Serra',
  faltaKm: 12.4,
  tempoEstimado: '≈ 3 h a pé',
  chegada: '~15:40',
  feitoKm: 14.6,
  pontos: const [
    PontoDeApoio(
      tipo: TipoDePonto.agua,
      titulo: 'Água',
      descricao: 'Bica pública',
      distanciaKm: 1.2,
    ),
    PontoDeApoio(
      tipo: TipoDePonto.comida,
      titulo: 'Comida',
      descricao: 'Mercearia do bairro',
      distanciaKm: 4.8,
    ),
    PontoDeApoio(
      tipo: TipoDePonto.pouso,
      titulo: 'Pouso',
      descricao: 'Pousada no centro',
      distanciaKm: 12.4,
    ),
  ],
  alerta: const AlertaDoTrecho(
    titulo: 'Trecho de rodovia em 2,3 km',
    texto: 'Use o acostamento, de frente para os carros.',
  ),
);

/// Já escuro, perto do fim da etapa 4 (tela "Caminho · Noite" do design).
final caminhadaDeNoite = MomentoDaCaminhada(
  etapa: etapasDeExemplo[3],
  totalDeEtapas: etapasDeExemplo.length,
  proximoPonto: 'Redenção da Serra',
  faltaKm: 1.8,
  tempoEstimado: '≈ 25 min',
  chegada: '~19:30',
  feitoKm: 25.2,
  pontos: const [
    PontoDeApoio(
      tipo: TipoDePonto.pouso,
      titulo: 'Pouso',
      descricao: 'Pousada no centro',
      distanciaKm: 1.8,
    ),
    PontoDeApoio(
      tipo: TipoDePonto.apoio,
      titulo: 'Ponto de apoio',
      descricao: 'Abrigo com luz',
      distanciaKm: 0.6,
    ),
  ],
  alerta: const AlertaDoTrecho(
    titulo: 'Escureceu: use a lanterna',
    texto: 'Caminhe de frente para os carros, de roupa clara.',
  ),
);

/// Clima e luz do dia mostrados no topo da aba Caminho.
const temperaturaDeExemplo = 34;
const anoiteceDeExemplo = '18:12';
const horaDeNoiteDeExemplo = '19:05';

/// Um ponto à frente na tela da etapa, ex.: "km 15,8 · Água · bica pública".
class PontoAFrente {
  const PontoAFrente({
    required this.km,
    required this.tipo,
    required this.texto,
  });

  final double km;
  final TipoDePonto tipo;
  final String texto;
}

/// Detalhe de uma etapa (tela "Etapa" do design).
class DetalheDaEtapa {
  const DetalheDaEtapa({
    required this.etapa,
    required this.horasAPe,
    required this.subidaM,
    required this.altitudeMinM,
    required this.altitudeMaxM,
    required this.perfil,
    required this.voceKm,
    required this.aFrente,
    required this.aviso,
  });

  final Etapa etapa;
  final int horasAPe;
  final int subidaM;
  final int altitudeMinM;
  final int altitudeMaxM;

  /// Altitudes (m) em pontos igualmente espaçados do km 0 ao fim.
  final List<double> perfil;

  /// Onde o peregrino está, ou null se não está nesta etapa.
  final double? voceKm;
  final List<PontoAFrente> aFrente;
  final String? aviso;
}

/// Detalhe de exemplo. A etapa de hoje tem os dados do design; as outras
/// usam um perfil genérico até o GPX chegar.
DetalheDaEtapa detalheDeExemplo(Etapa etapa) {
  if (etapa.numero == 4) {
    return DetalheDaEtapa(
      etapa: etapa,
      horasAPe: 7,
      subidaM: 280,
      altitudeMinM: 640,
      altitudeMaxM: 870,
      perfil: const [
        640, 660, 700, 690, 750, 800, 785, 830, 870, 835, 790, 805, 770, 735, //
        700, 690,
      ],
      voceKm: 14.6,
      aFrente: const [
        PontoAFrente(
          km: 15.8,
          tipo: TipoDePonto.agua,
          texto: 'Água · bica pública',
        ),
        PontoAFrente(
          km: 16.9,
          tipo: TipoDePonto.perigo,
          texto: 'Travessia de rodovia',
        ),
        PontoAFrente(
          km: 19.4,
          tipo: TipoDePonto.comida,
          texto: 'Comida · mercearia',
        ),
        PontoAFrente(
          km: 27,
          tipo: TipoDePonto.carimbo,
          texto: 'Pouso e carimbo',
        ),
      ],
      aviso: 'Pouca sombra do km 18 ao 24. Leve 2 litros de água.',
    );
  }
  return DetalheDaEtapa(
    etapa: etapa,
    horasAPe: (etapa.km / 4).round(),
    subidaM: 200,
    altitudeMinM: 540,
    altitudeMaxM: 760,
    perfil: const [600, 620, 680, 720, 760, 700, 650, 600, 560, 540, 580],
    voceKm: null,
    aFrente: [
      PontoAFrente(
        km: etapa.km.toDouble(),
        tipo: TipoDePonto.carimbo,
        texto: 'Pouso e carimbo em ${etapa.destino}',
      ),
    ],
    aviso: null,
  );
}
