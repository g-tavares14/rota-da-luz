import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/modelos/previa_da_caminhada.dart';

class AppDeTeste extends RotaDaLuzApp {
  const AppDeTeste({
    super.key,
    super.localInicial,
    super.modoTema,
    super.api,
    super.sessao,
  }) : super(previa: const _Previa());
}

class _Previa implements PreviaDaCaminhada {
  const _Previa();
  @override
  List<Etapa> get etapas => etapasDeExemplo;
  @override
  MomentoDaCaminhada get dia => caminhadaDeDia;
  @override
  MomentoDaCaminhada get noite => caminhadaDeNoite;
  @override
  String get hora => horaDeNoiteDeExemplo;
  @override
  String get anoitece => anoiteceDeExemplo;
  @override
  int get temperatura => temperaturaDeExemplo;
  @override
  DetalheDaEtapa detalhe(Etapa etapa) => detalheDeExemplo(etapa);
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
