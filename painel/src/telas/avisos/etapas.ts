/** "5", "5 e 6", "1, 2 e 3". */
export function juntar(numeros: number[]): string {
  const ordenados = [...numeros].sort((a, b) => a - b).map(String);
  if (ordenados.length <= 1) return ordenados.join("");
  return `${ordenados.slice(0, -1).join(", ")} e ${ordenados.at(-1)}`;
}

/** Onde estão as pessoas que recebem: "nas etapas 5 e 6", "na etapa 2", "na rota". */
export function descreverEtapas(escolhidas: number[], total: number): string {
  if (escolhidas.length === total) return "na rota";
  if (escolhidas.length === 1) return `na etapa ${escolhidas[0]}`;
  return `nas etapas ${juntar(escolhidas)}`;
}

/** Para a lista de avisos ativos: "Todas as etapas", "Etapa 6", "Etapas 5 e 6". */
export function etapasNoResumo(escolhidas: number[], total: number): string {
  if (escolhidas.length === total) return "Todas as etapas";
  if (escolhidas.length === 1) return `Etapa ${escolhidas[0]}`;
  return `Etapas ${juntar(escolhidas)}`;
}
