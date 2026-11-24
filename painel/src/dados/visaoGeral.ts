/** Dados de exemplo da visão geral (os mesmos do canvas de design). */

export const resumoDoDia = {
  data: "Quinta, 19 de novembro",
  atualizadoAs: "14:40",
};

export type Indicador = {
  titulo: string;
  valor: number;
  detalhe: string;
  /** Destaque amarelo e link para a página que resolve. */
  destaque?: boolean;
};

export const indicadores: Indicador[] = [
  {
    titulo: "Na rota agora",
    valor: 128,
    detalhe: "peregrinos com trilha ativa",
  },
  {
    titulo: "Sem sinal",
    valor: 6,
    detalhe: "há mais de 2 h · último ponto no mapa",
  },
  {
    titulo: "Alertas hoje",
    valor: 14,
    detalhe: "9 fora da rota · 5 “Tudo bem?”",
  },
  {
    titulo: "Certificados para revisar",
    valor: 3,
    detalhe: "47 liberados nesta semana",
    destaque: true,
  },
];

export type TipoDeEvento = "sos" | "alerta" | "revisao" | "chegada";

export type Evento = {
  hora: string;
  tipo: TipoDeEvento;
  titulo: string;
  quem: string;
  detalhe: string;
};

export const ultimosEventos: Evento[] = [
  {
    hora: "14:32",
    tipo: "sos",
    titulo: "SOS",
    quem: "Ana Paula Ribeiro",
    detalhe: "Etapa 4, km 14,6 · por SMS",
  },
  {
    hora: "14:20",
    tipo: "alerta",
    titulo: "Fora da rota",
    quem: "João Pedro Alves",
    detalhe: "Etapa 2 · a 260 m da trilha",
  },
  {
    hora: "14:05",
    tipo: "alerta",
    titulo: "“Tudo bem?” sem resposta",
    quem: "Luiz Carlos Prado",
    detalhe: "Etapa 5 · SMS foi ao contato",
  },
  {
    hora: "13:58",
    tipo: "revisao",
    titulo: "Certificado em revisão",
    quem: "Rafael Nunes",
    detalhe: "Velocidade alta: 42 km/h",
  },
  {
    hora: "13:12",
    tipo: "chegada",
    titulo: "Chegada",
    quem: "Grupo Paróquia São José",
    detalhe: "Aparecida · 12 certificados",
  },
];

export type Etapa = {
  numero: number;
  de: string;
  ate: string;
  /** Nome curto para caber na linha do gráfico. */
  rotulo: string;
  peregrinos: number;
  sos?: number;
};

export const etapas: Etapa[] = [
  {
    numero: 1,
    de: "Mogi das Cruzes",
    ate: "Guararema",
    rotulo: "Mogi das Cruzes → Guararema",
    peregrinos: 22,
  },
  {
    numero: 2,
    de: "Guararema",
    ate: "Santa Branca",
    rotulo: "Guararema → Santa Branca",
    peregrinos: 18,
  },
  {
    numero: 3,
    de: "Santa Branca",
    ate: "Paraibuna",
    rotulo: "Santa Branca → Paraibuna",
    peregrinos: 25,
  },
  {
    numero: 4,
    de: "Paraibuna",
    ate: "Redenção da Serra",
    rotulo: "Paraibuna → Redenção",
    peregrinos: 21,
    sos: 1,
  },
  {
    numero: 5,
    de: "Redenção da Serra",
    ate: "Taubaté",
    rotulo: "Redenção da Serra → Taubaté",
    peregrinos: 17,
  },
  {
    numero: 6,
    de: "Taubaté",
    ate: "Pindamonhangaba",
    rotulo: "Taubaté → Pindamonhangaba",
    peregrinos: 14,
  },
  {
    numero: 7,
    de: "Pindamonhangaba",
    ate: "Aparecida",
    rotulo: "Pindamonhangaba → Aparecida",
    peregrinos: 11,
  },
];

/**
 * Mapa esquemático (600×400) da rota. Desenho de exemplo, não é o GPX:
 * a linha e os pontos vêm do canvas de design.
 */
export const mapa = {
  trilha:
    "M91 360 L118 347 L133 318 L157 307 L183 298 L208 307 L224 300 L253 305 L286 290 L320 295 L339 265 L373 237 L379 202 L363 158 L367 124 L383 96 L408 76 L440 75 L476 63 L490 48 L509 40",
  cidades: [
    {
      nome: "Mogi das Cruzes",
      x: 91,
      y: 359.9,
      rotulo: { x: 60, y: 392, ancora: "start" },
    },
    {
      nome: "Guararema",
      x: 157,
      y: 306.8,
      rotulo: { x: 148, y: 290, ancora: "end" },
    },
    {
      nome: "Santa Branca",
      x: 223.8,
      y: 299.9,
      rotulo: { x: 226, y: 338, ancora: "middle" },
    },
    {
      nome: "Paraibuna",
      x: 319.8,
      y: 295.4,
      rotulo: { x: 322, y: 328, ancora: "middle" },
    },
    {
      nome: "Redenção da Serra",
      x: 372.9,
      y: 236.7,
      rotulo: { x: 392, y: 236, ancora: "start" },
    },
    {
      nome: "Taubaté",
      x: 367.2,
      y: 124,
      rotulo: { x: 350, y: 129, ancora: "end" },
    },
    {
      nome: "Pindamonhangaba",
      x: 408.2,
      y: 75.7,
      rotulo: { x: 393, y: 80, ancora: "end" },
    },
    {
      nome: "Roseira",
      x: 476.3,
      y: 63,
      rotulo: { x: 486, y: 94, ancora: "middle" },
    },
    {
      nome: "Aparecida",
      x: 509,
      y: 40,
      rotulo: { x: 509, y: 22, ancora: "middle" },
    },
  ],
  semSinal: [
    [187.3, 310.1],
    [257.4, 313.5],
    [290.6, 300.9],
    [384.5, 188.0],
    [373.9, 150.7],
    [389.4, 103.7],
  ],
  sos: { x: 344.7, y: 260.4, rotulo: "SOS · Ana" },
  peregrinos: [
    [134.6, 324.4],
    [125.8, 333.0],
    [127.4, 344.6],
    [114.8, 343.0],
    [113.6, 345.4],
    [116.1, 344.3],
    [103.6, 351.1],
    [118.8, 347.7],
    [108.4, 344.9],
    [111.3, 350.8],
    [124.0, 343.2],
    [136.8, 315.1],
    [105.5, 356.5],
    [133.5, 316.4],
    [127.9, 322.5],
    [146.8, 316.8],
    [139.3, 322.3],
    [113.4, 349.9],
    [136.7, 321.0],
    [116.7, 339.3],
    [124.4, 323.4],
    [125.9, 317.5],
    [188.1, 299.5],
    [169.0, 302.5],
    [191.2, 299.0],
    [214.8, 309.2],
    [211.1, 301.3],
    [163.3, 302.9],
    [169.7, 305.6],
    [175.6, 295.1],
    [178.0, 298.4],
    [204.1, 304.8],
    [180.2, 301.7],
    [163.6, 300.3],
    [200.0, 307.7],
    [166.2, 297.3],
    [190.2, 302.9],
    [163.0, 303.9],
    [176.1, 294.3],
    [246.3, 300.5],
    [266.9, 292.4],
    [283.0, 297.1],
    [283.3, 284.5],
    [283.8, 293.0],
    [232.7, 299.7],
    [285.9, 296.9],
    [305.9, 294.2],
    [281.0, 299.1],
    [249.1, 304.1],
    [236.2, 305.8],
    [281.8, 287.4],
    [248.0, 304.1],
    [292.1, 285.8],
    [258.1, 302.4],
    [255.5, 309.3],
    [288.1, 296.8],
    [283.5, 293.8],
    [255.2, 303.6],
    [266.1, 298.4],
    [236.1, 306.8],
    [244.6, 302.6],
    [306.1, 293.4],
    [359.1, 243.9],
    [339.4, 262.6],
    [333.4, 270.6],
    [342.5, 268.5],
    [362.9, 237.7],
    [351.1, 255.5],
    [332.8, 263.1],
    [334.2, 268.1],
    [337.6, 269.9],
    [334.1, 267.7],
    [338.8, 278.1],
    [343.0, 271.4],
    [331.2, 281.9],
    [346.9, 262.3],
    [346.3, 265.8],
    [342.7, 253.8],
    [352.7, 255.8],
    [334.8, 277.8],
    [357.5, 245.5],
    [326.1, 280.0],
    [367.4, 172.6],
    [375.2, 220.5],
    [370.6, 175.8],
    [379.8, 192.5],
    [362.0, 165.4],
    [381.9, 192.5],
    [377.8, 206.1],
    [378.8, 198.1],
    [358.3, 152.5],
    [371.9, 208.1],
    [377.1, 215.5],
    [377.3, 179.4],
    [373.0, 184.7],
    [371.3, 224.3],
    [374.2, 199.2],
    [394.5, 85.2],
    [373.8, 113.3],
    [370.1, 110.0],
    [384.0, 87.8],
    [393.4, 86.6],
    [373.6, 117.7],
    [404.7, 82.8],
    [401.4, 89.1],
    [376.8, 106.6],
    [392.4, 86.6],
    [402.1, 79.2],
    [365.4, 115.7],
    [375.3, 96.1],
    [496.2, 52.3],
    [468.8, 60.7],
    [475.4, 54.3],
    [484.8, 63.1],
    [442.9, 67.0],
    [499.3, 41.4],
    [468.5, 60.3],
    [468.5, 63.5],
    [482.7, 56.1],
    [480.5, 50.6],
    [503.8, 37.8],
  ],
} as const;
