/**
 * Pontos de carimbo de exemplo (os do canvas de design). Coordenadas
 * aproximadas do centro de cada cidade, só para o layout: as oficiais
 * vêm do cadastro dos painéis.
 */
import type { TomDoSelo } from "../componentes/Selo";

/** Raios que a equipe escolhe com um toque; o cadastro aceita outros. */
export const areasSugeridas = [100, 150, 200, 300];

export type PontoDeCarimbo = {
  numero: number;
  cidade: string;
  painel: string;
  coordenadas: string;
  /** Raio em metros. */
  area: number;
  carimbosHoje: number;
  porQr: number;
  situacao: { texto: string; tom: TomDoSelo };
  qr: { texto: string; tom: TomDoSelo; detalhe: string };
};

const qrOk = {
  texto: "Funcionando",
  tom: "ok" as const,
  detalhe: "Nenhum aviso de problema hoje.",
};

export const pontos: PontoDeCarimbo[] = [
  {
    numero: 1,
    cidade: "Mogi das Cruzes",
    painel: "Estação Estudantes",
    coordenadas: "-23.5229, -46.1857",
    area: 150,
    carimbosHoje: 31,
    porQr: 0,
    situacao: { texto: "Ativo", tom: "ok" },
    qr: qrOk,
  },
  {
    numero: 2,
    cidade: "Guararema",
    painel: "Estação ferroviária",
    coordenadas: "-23.4112, -46.0369",
    area: 150,
    carimbosHoje: 24,
    porQr: 1,
    situacao: { texto: "Ativo", tom: "ok" },
    qr: qrOk,
  },
  {
    numero: 3,
    cidade: "Santa Branca",
    painel: "Praça da Matriz",
    coordenadas: "-23.3965, -45.8838",
    area: 100,
    carimbosHoje: 19,
    porQr: 2,
    situacao: { texto: "Ativo", tom: "ok" },
    qr: qrOk,
  },
  {
    numero: 4,
    cidade: "Paraibuna",
    painel: "Igreja matriz",
    coordenadas: "-23.3872, -45.6639",
    area: 150,
    carimbosHoje: 22,
    porQr: 1,
    situacao: { texto: "Ativo", tom: "ok" },
    qr: qrOk,
  },
  {
    numero: 5,
    cidade: "Redenção da Serra",
    painel: "Praça central",
    coordenadas: "-23.2636, -45.5422",
    area: 200,
    carimbosHoje: 9,
    porQr: 6,
    situacao: { texto: "QR danificado", tom: "alerta" },
    qr: {
      texto: "Danificado",
      tom: "alerta",
      detalhe:
        "3 peregrinos avisaram hoje que o QR não lê. A etiqueta NFC funciona: última leitura às 13:05.",
    },
  },
  {
    numero: 6,
    cidade: "Taubaté",
    painel: "Catedral",
    coordenadas: "-23.0262, -45.5559",
    area: 100,
    carimbosHoje: 17,
    porQr: 0,
    situacao: { texto: "Ativo", tom: "ok" },
    qr: qrOk,
  },
  {
    numero: 7,
    cidade: "Pindamonhangaba",
    painel: "Igreja matriz",
    coordenadas: "-22.9246, -45.4613",
    area: 150,
    carimbosHoje: 15,
    porQr: 1,
    situacao: { texto: "Ativo", tom: "ok" },
    qr: qrOk,
  },
  {
    numero: 8,
    cidade: "Roseira",
    painel: "Praça da igreja",
    coordenadas: "-22.8972, -45.3051",
    area: 100,
    carimbosHoje: 6,
    porQr: 5,
    situacao: { texto: "Revisar área", tom: "semSinal" },
    qr: {
      texto: "Funcionando",
      tom: "ok",
      detalhe:
        "5 dos 6 carimbos de hoje vieram por QR: a área automática pode estar pequena.",
    },
  },
  {
    numero: 9,
    cidade: "Aparecida",
    painel: "Santuário Nacional · chegada",
    coordenadas: "-22.8486, -45.2300",
    area: 250,
    carimbosHoje: 13,
    porQr: 0,
    situacao: { texto: "Ativo", tom: "ok" },
    qr: qrOk,
  },
];
