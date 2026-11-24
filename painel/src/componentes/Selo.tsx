import type { ReactNode } from "react";
import estilos from "./Selo.module.css";

/**
 * Selo de situação. O texto sempre diz o estado; a cor só reforça.
 * - sos: vermelho, só para SOS
 * - alerta: laranja com texto preto
 * - semSinal: borda tracejada, sem cor
 * - ok: contorno azul
 * - revisao: amarelo
 * - feito: preto
 */
export type TomDoSelo =
  "sos" | "alerta" | "semSinal" | "ok" | "revisao" | "feito";

export function Selo({
  tom,
  children,
}: {
  tom: TomDoSelo;
  children: ReactNode;
}) {
  return <span className={`${estilos.selo} ${estilos[tom]}`}>{children}</span>;
}
