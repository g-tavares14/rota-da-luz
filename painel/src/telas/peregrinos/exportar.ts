import type { Peregrino } from "../../dados/peregrinos";

const colunas = [
  "Peregrino",
  "Como",
  "Onde está",
  "Trecho",
  "Último sinal",
  "Meio",
  "Carimbos",
  "Situação",
];

function celula(valor: string | number): string {
  const texto = String(valor);
  return /[";\n]/.test(texto) ? `"${texto.replace(/"/g, '""')}"` : texto;
}

/**
 * CSV com ponto e vírgula, que é o que o Excel em português abre direto.
 * Não leva celular nem documento: a lista exportada pode circular.
 */
export function listaEmCsv(lista: Peregrino[]): string {
  const linhas = lista.map((p) =>
    [
      p.nome,
      p.modo,
      p.onde,
      p.trecho,
      p.ultimoSinal,
      p.meioDoSinal,
      `${p.carimbos}/9`,
      p.situacao.texto,
    ]
      .map(celula)
      .join(";"),
  );
  return [colunas.join(";"), ...linhas].join("\r\n");
}

export function baixarCsv(nomeDoArquivo: string, conteudo: string | Blob) {
  // O CSV da API já traz o BOM necessário para o Excel reconhecer os acentos.
  const arquivo =
    typeof conteudo === "string"
      ? new Blob(["﻿", conteudo], {
          type: "text/csv;charset=utf-8",
        })
      : conteudo;
  const endereco = URL.createObjectURL(arquivo);
  const link = document.createElement("a");
  link.href = endereco;
  link.download = nomeDoArquivo;
  link.click();
  URL.revokeObjectURL(endereco);
}
