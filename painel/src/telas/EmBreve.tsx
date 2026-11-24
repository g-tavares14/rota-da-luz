import { CabecalhoDaPagina } from "../componentes/CabecalhoDaPagina";
import { FaixaSos } from "../componentes/FaixaSos";

/** Página provisória enquanto a tela de verdade não chega. */
export function EmBreve({ titulo }: { titulo: string }) {
  return (
    <>
      <FaixaSos />
      <CabecalhoDaPagina
        titulo={titulo}
        resumo="Esta página chega nas próximas entregas."
      />
    </>
  );
}
