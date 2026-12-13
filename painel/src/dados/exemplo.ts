/**
 * Dados de exemplo, só para o layout (os mesmos do canvas de design).
 * Nomes, horários e contagens são inventados. Quando a API existir,
 * estas constantes dão lugar às respostas dela.
 */

export const plantonista = {
  nome: "Carla Mendes",
  iniciais: "CM",
  papel: "Plantão de hoje",
};

export const sosAtivo = {
  peregrina: "Ana Paula Ribeiro",
  primeiroNome: "Ana",
  hora: "14:32",
  haQuantoTempo: "há 8 min",
  onde: "Etapa 4, km 14,6",
  comoChegou: "a posição chegou por SMS",
};

export const contagensDoMenu = {
  ocorrenciasAbertas: 1,
  certificadosParaRevisar: 3,
};

export const rota = {
  km: 201,
  cidades: [
    "Mogi das Cruzes",
    "Guararema",
    "Santa Branca",
    "Paraibuna",
    "Redenção da Serra",
    "Taubaté",
    "Pindamonhangaba",
    "Roseira",
    "Aparecida",
  ],
} as const;

export type Cidade = (typeof rota.cidades)[number];
