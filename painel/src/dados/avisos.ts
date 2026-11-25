/** Avisos de exemplo (os do canvas de design). */
import type { NomeDoIcone } from "../componentes/Icone";

export type TipoDeAviso = "clima" | "trecho" | "desvio" | "geral";

export const tiposDeAviso: {
  id: TipoDeAviso;
  rotulo: string;
  icone: NomeDoIcone;
  /** Cor do ícone no app: laranja para risco, branco para o resto. */
  risco: boolean;
}[] = [
  { id: "clima", rotulo: "Clima", icone: "raio", risco: true },
  { id: "trecho", rotulo: "Trecho fechado", icone: "alerta", risco: true },
  { id: "desvio", rotulo: "Desvio", icone: "desvio", risco: false },
  { id: "geral", rotulo: "Geral", icone: "megafone", risco: false },
];

export const LIMITE_DO_SMS = 160;

export const validades = [
  { id: "hoje-20", rotulo: "Hoje, 20:00", curto: "até 20:00" },
  { id: "amanha-08", rotulo: "Amanhã, 08:00", curto: "até amanhã, 08:00" },
  { id: "outra", rotulo: "Escolher data e hora", curto: "" },
];

export const rascunhoInicial = {
  tipo: "clima" as TipoDeAviso,
  etapas: [5, 6],
  titulo: "Tempestade à tarde",
  mensagem:
    "Raios das 16h às 19h. Procure abrigo coberto. Não fique debaixo de árvores nem em campo aberto.",
  validade: "hoje-20",
  sms: true,
};

export type AvisoAtivo = { id: string; titulo: string; detalhe: string };

export const avisosAtivos: AvisoAtivo[] = [
  {
    id: "calor",
    titulo: "Calor forte: até 34 °C",
    detalhe: "Todas as etapas · até 18:00",
  },
  {
    id: "desvio-6",
    titulo: "Desvio na etapa 6",
    detalhe: "Etapa 6 · até 30/11",
  },
];
