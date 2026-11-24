/**
 * Casos de certificado em revisão. O de Rafael é o do canvas de design;
 * os de Juliana e do grupo de Jacareí seguem o resumo do design, com os
 * detalhes inventados no mesmo formato.
 */

export type ResultadoDoSinal = "ok" | "atencao" | "naoSeAplica";

export type Sinal = {
  sinal: string;
  resultado: ResultadoDoSinal;
  oQueVimos: string;
};

export type TrechoDaTrilha = {
  /** Etapa a que o trecho pertence. */
  etapa: number;
  km: number;
  registrado: boolean;
};

export type Caso = {
  id: string;
  nome: string;
  resumo: string;
  chegada: string;
  alerta: string;
  emRevisaoDesde: string;
  trilha: TrechoDaTrilha[];
  semTrilha?: string;
  descricaoDaTrilha: string;
  sinais: Sinal[];
  explicacao: string;
};

/** km de cada etapa, de Mogi das Cruzes a Aparecida (exemplo). */
export const kmPorEtapa = [31, 26, 30, 27, 33, 24, 30];

const trilhaCompleta: TrechoDaTrilha[] = kmPorEtapa.map((km, i) => ({
  etapa: i + 1,
  km,
  registrado: true,
}));

const sinaisOk = {
  assinatura: {
    sinal: "Assinatura do app e integridade do celular",
    resultado: "ok",
    oQueVimos: "App original, dados sem edição",
  },
  simulada: {
    sinal: "Localização simulada",
    resultado: "ok",
    oQueVimos: "Nenhum app de GPS falso",
  },
  horario: {
    sinal: "Horário do GPS",
    resultado: "ok",
    oQueVimos: "Relógio do celular confere",
  },
} satisfies Record<string, Sinal>;

export const casos: Caso[] = [
  {
    id: "rafael",
    nome: "Rafael Nunes",
    resumo: "De bike · 16 a 18/11 · 201 km · 9 de 9 carimbos",
    chegada: "De bike · chegou em 18/11",
    alerta: "2 sinais: trilha e velocidade",
    emRevisaoDesde: "13:58",
    trilha: [
      { etapa: 1, km: 31, registrado: true },
      { etapa: 2, km: 26, registrado: true },
      { etapa: 3, km: 2, registrado: true },
      { etapa: 3, km: 28, registrado: false },
      { etapa: 4, km: 27, registrado: true },
      { etapa: 5, km: 33, registrado: true },
      { etapa: 6, km: 24, registrado: true },
      { etapa: 7, km: 30, registrado: true },
    ],
    semTrilha: "Sem trilha: 28 km entre Santa Branca e Paraibuna",
    descricaoDaTrilha:
      "Trilha registrada em quase toda a rota. Na etapa 3, entre Santa Branca e Paraibuna, faltam 28 km de trilha.",
    sinais: [
      sinaisOk.assinatura,
      sinaisOk.simulada,
      sinaisOk.horario,
      {
        sinal: "Passos × distância",
        resultado: "naoSeAplica",
        oQueVimos: "Fez a rota de bike",
      },
      {
        sinal: "Trilha GPS contínua",
        resultado: "atencao",
        oQueVimos: "Sem trilha por 28 km na etapa 3",
      },
      {
        sinal: "Ordem dos pontos e velocidade",
        resultado: "atencao",
        oQueVimos: "Santa Branca → Paraibuna em 43 min: média de 42 km/h",
      },
      {
        sinal: "QR e localização",
        resultado: "ok",
        oQueVimos: "Os 9 carimbos vieram pela área do painel",
      },
    ],
    explicacao:
      "Carona em um trecho, ou o celular ficou sem bateria e o app parou de gravar. Pergunte antes de decidir: a maioria dos casos tem explicação simples.",
  },
  {
    id: "juliana",
    nome: "Juliana Prates",
    resumo: "A pé · 18 a 24/11 · 201 km · 9 de 9 carimbos",
    chegada: "A pé · chegou hoje, 11:20",
    alerta: "1 sinal: QR lido a 3 km do painel",
    emRevisaoDesde: "11:21",
    trilha: trilhaCompleta,
    descricaoDaTrilha: "Trilha registrada em toda a rota.",
    sinais: [
      sinaisOk.assinatura,
      sinaisOk.simulada,
      sinaisOk.horario,
      {
        sinal: "Passos × distância",
        resultado: "ok",
        oQueVimos: "Passos compatíveis com 201 km a pé",
      },
      {
        sinal: "Trilha GPS contínua",
        resultado: "ok",
        oQueVimos: "Sem buracos na trilha",
      },
      {
        sinal: "Ordem dos pontos e velocidade",
        resultado: "ok",
        oQueVimos: "Pontos na ordem, ritmo de caminhada",
      },
      {
        sinal: "QR e localização",
        resultado: "atencao",
        oQueVimos: "QR de Redenção da Serra lido a 3 km do painel",
      },
    ],
    explicacao:
      "Foto do QR tirada por outra pessoa, ou o celular demorou para achar o GPS. O QR do ponto 5 está danificado, então ela pode ter usado uma foto. A trilha passa pelo painel.",
  },
  {
    id: "jacarei",
    nome: "Grupo Jovens de Jacareí",
    resumo: "8 pessoas · a pé · 11 a 17/11 · 201 km · 9 de 9 carimbos",
    chegada: "8 pessoas · a pé · chegou em 17/11",
    alerta: "1 sinal: poucos passos na etapa 5",
    emRevisaoDesde: "09:40",
    trilha: trilhaCompleta,
    descricaoDaTrilha: "Trilha registrada em toda a rota.",
    sinais: [
      sinaisOk.assinatura,
      sinaisOk.simulada,
      sinaisOk.horario,
      {
        sinal: "Passos × distância",
        resultado: "atencao",
        oQueVimos: "Etapa 5: 9.800 passos para 33 km",
      },
      {
        sinal: "Trilha GPS contínua",
        resultado: "ok",
        oQueVimos: "Sem buracos na trilha",
      },
      {
        sinal: "Ordem dos pontos e velocidade",
        resultado: "ok",
        oQueVimos: "Pontos na ordem, ritmo de caminhada",
      },
      {
        sinal: "QR e localização",
        resultado: "ok",
        oQueVimos: "Os 9 carimbos vieram pela área do painel",
      },
    ],
    explicacao:
      "O celular do grupo pode ter ido na mochila de apoio ou no carro de apoio nesse dia. Pergunte ao responsável do grupo antes de decidir.",
  },
];

export const totaisIniciais = { liberados: 47, recusados: 1 };
