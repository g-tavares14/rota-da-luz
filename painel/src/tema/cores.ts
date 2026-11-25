/**
 * Paleta "Sol", a mesma do app (app/lib/tema/cores.dart).
 * Nas folhas de estilo use as variáveis CSS de base.css (--tinta etc.);
 * este arquivo existe para os testes de contraste e para SVGs gerados em código.
 */
export const cores = {
  tinta: "#111111",
  branco: "#FFFFFF",
  grafite: "#3D3D3D",
  papel: "#F4F2EC",
  amareloLuz: "#FFD000",
  azulRota: "#0047BB",
  azulEscuro: "#002F7A",
  laranja: "#FF7A00",
  vermelhoSos: "#C8102E",
  cinzaMenu: "#C9C9C9",
} as const;

export type NomeDaCor = keyof typeof cores;

function canal(c: number): number {
  const s = c / 255;
  return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
}

function luminancia(hex: string): number {
  const n = Number.parseInt(hex.slice(1), 16);
  const r = (n >> 16) & 255;
  const g = (n >> 8) & 255;
  const b = n & 255;
  return 0.2126 * canal(r) + 0.7152 * canal(g) + 0.0722 * canal(b);
}

/** Razão de contraste da WCAG entre duas cores em #RRGGBB. */
export function contraste(a: string, b: string): number {
  const la = luminancia(a);
  const lb = luminancia(b);
  const [claro, escuro] = la > lb ? [la, lb] : [lb, la];
  return (claro + 0.05) / (escuro + 0.05);
}
