import { useEffect, useState } from "react";

export type Usuario = { id: string; name: string };
export const expirou = "painel:sessao-expirada";

async function consultar(
  rota: string,
  dados?: unknown,
  metodo = dados === undefined ? "GET" : "POST",
  signal?: AbortSignal,
): Promise<Response> {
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
  if (!resposta.ok) {
    const corpo = await resposta.json();
    throw Object.assign(
      new Error(corpo.message ?? "Falha ao consultar o painel."),
      { status: resposta.status },
    );
  }
  return resposta;
}

export async function pedir<T>(
  ...args: Parameters<typeof consultar>
): Promise<T> {
  const resposta = await consultar(...args);
  return resposta.status === 204 ? (undefined as T) : resposta.json();
}

export async function csvPeregrinos(busca: string, signal: AbortSignal) {
  const rota = "pilgrims.csv?" + new URLSearchParams({ q: busca });
  const resposta = await consultar(rota, undefined, "GET", signal);
  if (
    resposta.status !== 200 ||
    resposta.headers.get("content-type")?.split(";")[0] !== "text/csv"
  ) {
    throw new Error("Não foi possível gerar o CSV. Tente novamente.");
  }
  // Só oferecer o arquivo se todo o corpo chegar, inclusive em caso de
  // desconexão durante uma exportação grande.
  return resposta.blob();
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
    status?: number;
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
        if (!controle.signal.aborted)
          salvar({ chave, erro: mensagem(erro), status: erro?.status });
      });
    return () => controle.abort();
  }, [rota, chave]);
  return {
    ...(estado?.chave === chave ? estado : {}),
    recarregar: () => atualizar((v) => v + 1),
  };
}
