import { useEffect, useState } from "react";

export type Usuario = { id: string; name: string };
export const expirou = "painel:sessao-expirada";

export async function pedir<T>(
  rota: string,
  dados?: unknown,
  metodo = dados === undefined ? "GET" : "POST",
  signal?: AbortSignal,
): Promise<T> {
  const resposta = await fetch("/v1/panel/" + rota, {
    method: metodo,
    credentials: "same-origin",
    cache: "no-store",
    signal,
    headers: dados === undefined ? {} : { "Content-Type": "application/json" },
    body: JSON.stringify(dados),
  });
  if (resposta.status === 401 && rota !== "login")
    window.dispatchEvent(new Event(expirou));
  if (resposta.status === 204) return undefined as T;
  const corpo = await resposta.json();
  if (!resposta.ok)
    throw Object.assign(
      new Error(corpo.message ?? "Falha ao consultar o painel."),
      { status: resposta.status },
    );
  return corpo as T;
}

export function mensagem(erro: unknown) {
  return erro instanceof Error && !(erro instanceof TypeError)
    ? erro.message
    : "Não foi possível acessar o painel. Verifique a conexão.";
}

export function useDados<T>(rota: string) {
  const [estado, salvar] = useState<{
    chave: string;
    dados?: T;
    erro?: string;
  }>();
  const [versao, atualizar] = useState(0);
  const chave = rota + "#" + versao;
  useEffect(() => {
    const controle = new AbortController();
    pedir<T>(rota, undefined, "GET", controle.signal)
      .then((dados) => {
        if (!controle.signal.aborted) salvar({ chave, dados });
      })
      .catch((erro) => {
        if (!controle.signal.aborted) salvar({ chave, erro: mensagem(erro) });
      });
    return () => controle.abort();
  }, [rota, chave]);
  return {
    ...(estado?.chave === chave ? estado : {}),
    recarregar: () => atualizar((v) => v + 1),
  };
}
