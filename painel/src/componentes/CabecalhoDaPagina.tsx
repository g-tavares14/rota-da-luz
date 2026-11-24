import type { ReactNode } from "react";
import estilos from "./CabecalhoDaPagina.module.css";

type Props = {
  titulo: string;
  /** Linha de apoio sob o título. */
  resumo?: ReactNode;
  /** Botão ou link à direita do título. */
  acao?: ReactNode;
  /** "linha": resumo curto em negrito (Visão geral, Peregrinos). "texto": parágrafo explicativo. */
  tipoDeResumo?: "linha" | "texto";
};

export function CabecalhoDaPagina({
  titulo,
  resumo,
  acao,
  tipoDeResumo = "linha",
}: Props) {
  return (
    <div className={estilos.cabecalho}>
      <div className={estilos.titulos}>
        <h1 className={estilos.titulo}>{titulo}</h1>
        {resumo &&
          (tipoDeResumo === "linha" ? (
            <span className={estilos.linha}>{resumo}</span>
          ) : (
            <p className={estilos.texto}>{resumo}</p>
          ))}
      </div>
      {acao}
    </div>
  );
}
