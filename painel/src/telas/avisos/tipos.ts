export const tiposDeAviso = [
  { id: "weather", rotulo: "Clima", icone: "raio", risco: true },
  { id: "closure", rotulo: "Trecho fechado", icone: "alerta", risco: true },
  { id: "detour", rotulo: "Desvio", icone: "desvio", risco: false },
  { id: "general", rotulo: "Geral", icone: "megafone", risco: false },
] as const;

export type TipoDeAviso = (typeof tiposDeAviso)[number]["id"];
