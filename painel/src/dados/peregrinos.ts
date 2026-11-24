/** Lista de peregrinos de exemplo (a mesma do canvas de design). */
import type { TomDoSelo } from "../componentes/Selo";

export type Filtro = "todos" | "naRota" | "comAlerta" | "semSinal" | "chegaram";

export const filtros: { id: Filtro; rotulo: string; total: number }[] = [
  { id: "todos", rotulo: "Todos", total: 169 },
  { id: "naRota", rotulo: "Na rota", total: 128 },
  { id: "comAlerta", rotulo: "Com alerta", total: 3 },
  { id: "semSinal", rotulo: "Sem sinal", total: 6 },
  { id: "chegaram", rotulo: "Chegaram", total: 41 },
];

export const resumo = { naRota: 128, chegaramNaSemana: 41 };

export type Peregrino = {
  id: string;
  nome: string;
  modo: string;
  /** Etapa atual; vazio para quem já chegou. */
  etapa?: number;
  onde: string;
  trecho: string;
  ultimoSinal: string;
  meioDoSinal: string;
  carimbos: number;
  situacao: { texto: string; tom: TomDoSelo };
  filtros: Filtro[];
  acao: { texto: string; para: string };
  celular: string;
  documentoFinal: string;
};

export const peregrinos: Peregrino[] = [
  {
    id: "ana",
    nome: "Ana Paula Ribeiro",
    modo: "A pé",
    etapa: 4,
    onde: "Etapa 4 · km 14,6",
    trecho: "Paraibuna → Redenção",
    ultimoSinal: "14:38",
    meioDoSinal: "por SMS",
    carimbos: 4,
    situacao: { texto: "SOS ativo", tom: "sos" },
    filtros: ["naRota", "comAlerta"],
    acao: { texto: "Abrir", para: "/ocorrencias" },
    celular: "12991234567",
    documentoFinal: "456789",
  },
  {
    id: "joao",
    nome: "João Pedro Alves",
    modo: "A pé",
    etapa: 2,
    onde: "Etapa 2",
    trecho: "Guararema → Santa Branca",
    ultimoSinal: "14:20",
    meioDoSinal: "internet",
    carimbos: 2,
    situacao: { texto: "Fora da rota · 260 m", tom: "alerta" },
    filtros: ["naRota", "comAlerta"],
    acao: { texto: "Ver", para: "#joao" },
    celular: "11987650001",
    documentoFinal: "120034",
  },
  {
    id: "luiz",
    nome: "Luiz Carlos Prado",
    modo: "A pé",
    etapa: 5,
    onde: "Etapa 5",
    trecho: "Redenção → Taubaté",
    ultimoSinal: "12:05",
    meioDoSinal: "parado há 2 h",
    carimbos: 5,
    situacao: { texto: "Sem resposta", tom: "alerta" },
    filtros: ["naRota", "comAlerta"],
    acao: { texto: "Ver", para: "#luiz" },
    celular: "12988880002",
    documentoFinal: "330021",
  },
  {
    id: "tereza",
    nome: "Tereza Lima",
    modo: "A pé",
    etapa: 3,
    onde: "Etapa 3",
    trecho: "Santa Branca → Paraibuna",
    ultimoSinal: "11:50",
    meioDoSinal: "internet",
    carimbos: 3,
    situacao: { texto: "Sem sinal · 2 h 50", tom: "semSinal" },
    filtros: ["naRota", "semSinal"],
    acao: { texto: "Ver", para: "#tereza" },
    celular: "11977770003",
    documentoFinal: "781200",
  },
  {
    id: "mariana",
    nome: "Mariana Costa",
    modo: "De bike",
    etapa: 6,
    onde: "Etapa 6",
    trecho: "Taubaté → Pindamonhangaba",
    ultimoSinal: "14:31",
    meioDoSinal: "internet",
    carimbos: 6,
    situacao: { texto: "Na rota", tom: "ok" },
    filtros: ["naRota"],
    acao: { texto: "Ver", para: "#mariana" },
    celular: "12966660004",
    documentoFinal: "905512",
  },
  {
    id: "paulo",
    nome: "Paulo Henrique Souza",
    modo: "A pé",
    etapa: 7,
    onde: "Etapa 7",
    trecho: "Pindamonhangaba → Aparecida",
    ultimoSinal: "14:36",
    meioDoSinal: "internet",
    carimbos: 8,
    situacao: { texto: "Na rota", tom: "ok" },
    filtros: ["naRota"],
    acao: { texto: "Ver", para: "#paulo" },
    celular: "11955550005",
    documentoFinal: "440098",
  },
  {
    id: "carlos",
    nome: "Carlos Eduardo Dias",
    modo: "De bike",
    etapa: 4,
    onde: "Etapa 4",
    trecho: "Paraibuna → Redenção",
    ultimoSinal: "14:25",
    meioDoSinal: "internet",
    carimbos: 4,
    situacao: { texto: "Na rota", tom: "ok" },
    filtros: ["naRota"],
    acao: { texto: "Ver", para: "#carlos" },
    celular: "12944440006",
    documentoFinal: "218876",
  },
  {
    id: "beatriz",
    nome: "Beatriz Ramos",
    modo: "A pé",
    etapa: 1,
    onde: "Etapa 1",
    trecho: "Mogi das Cruzes → Guararema",
    ultimoSinal: "14:29",
    meioDoSinal: "internet",
    carimbos: 1,
    situacao: { texto: "Na rota", tom: "ok" },
    filtros: ["naRota"],
    acao: { texto: "Ver", para: "#beatriz" },
    celular: "11933330007",
    documentoFinal: "667301",
  },
  {
    id: "rafael",
    nome: "Rafael Nunes",
    modo: "De bike",
    onde: "Chegou em 18/11",
    trecho: "Aparecida",
    ultimoSinal: "18/11",
    meioDoSinal: "internet",
    carimbos: 9,
    situacao: { texto: "Em revisão", tom: "revisao" },
    filtros: ["chegaram"],
    acao: { texto: "Revisar", para: "/certificados" },
    celular: "12922220008",
    documentoFinal: "150043",
  },
  {
    id: "grupo-sao-jose",
    nome: "Grupo Paróquia São José",
    modo: "12 pessoas · a pé",
    onde: "Chegou hoje",
    trecho: "Aparecida",
    ultimoSinal: "13:12",
    meioDoSinal: "internet",
    carimbos: 9,
    situacao: { texto: "Certificado liberado", tom: "feito" },
    filtros: ["chegaram"],
    acao: { texto: "Ver", para: "#grupo-sao-jose" },
    celular: "12911110009",
    documentoFinal: "000912",
  },
];
