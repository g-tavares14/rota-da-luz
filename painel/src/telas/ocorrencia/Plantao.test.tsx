import { act, fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { afterEach, expect, it, vi } from "vitest";
import { App } from "../../App";

const hora = "2026-12-14T13:57:30Z";
const aberta = { id: "ref-1", status: "open", received_at: hora, owner: null };
const assumida = { ...aberta, status: "acknowledged", owner: "Equipe A" };
const dados = {
  recorded_at: hora,
  acknowledged_at: null,
  name: "Peregrino de teste",
  mode: "bike",
  phone: "+5511999990061",
  emergency_name: "Contato de teste",
  emergency_phone: "+5511999990062",
  lat: -22.9,
  lon: -45.9,
  accuracy_m: 5,
  position_at: hora,
  battery_pct: 0,
  contact_status: "accepted",
  provisional: true,
};
const lista = "/v1/panel/incidents?active=true";
const detalhe = "/v1/panel/incidents/ref-1";

async function entrar(resposta: typeof fetch, inicio = "/ocorrencias") {
  vi.useFakeTimers();
  const api = vi.fn<typeof fetch>(async (url, opcoes) => {
    if (url === "/v1/panel/me")
      return Response.json({ user: { id: "equipe", name: "Equipe A" } });
    if (url === "/v1/panel/overview") return Response.json({ pending: 1 });
    return resposta(url, opcoes);
  });
  vi.stubGlobal("fetch", api);
  await act(async () => {
    render(
      <MemoryRouter initialEntries={[inicio]}>
        <App />
      </MemoryRouter>,
    );
  });
  return api;
}
async function clicar(nome: string) {
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: nome }));
  });
}
async function passar(ms: number) {
  await act(async () => {
    await vi.advanceTimersByTimeAsync(ms);
  });
}

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

it("mostra o SOS no resumo em 10 s e mantém o alerta até recuperar a conexão", async () => {
  const anterior = {
    ...assumida,
    id: "anterior",
    received_at: "2026-12-14T12:00:00Z",
  };
  const servico = vi
    .fn<typeof fetch>()
    .mockResolvedValueOnce(Response.json([]))
    .mockResolvedValueOnce(Response.json([anterior, aberta]))
    .mockRejectedValueOnce(new TypeError())
    .mockResolvedValueOnce(Response.json([]));
  await entrar(servico, "/");
  await passar(9999);
  expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  await passar(1);
  const alerta = screen.getByRole("alert");
  expect(alerta).toHaveTextContent("2 ocorrências ativas");
  expect(alerta).toHaveTextContent(/Sem atendimento desde .*10:57:30/);
  await passar(10000);
  expect(alerta).toBeVisible();
  expect(
    screen.getByText(/Monitoramento interrompido.*Última atualização/),
  ).toBeVisible();
  await act(async () => {
    fireEvent.click(screen.getByRole("link", { name: /Ver ocorrências/ }));
  });
  expect(screen.getByText("Referência: ref-1")).toBeVisible();
  expect(screen.getByText("Em atendimento · Equipe A")).toBeVisible();
  await act(async () => {
    fireEvent(document, new Event("visibilitychange"));
  });
  expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  expect(screen.getByText("Nenhuma ocorrência ativa.")).toBeVisible();
  expect(servico.mock.calls.map(([url]) => url)).toEqual(Array(4).fill(lista));
});

it("não declara a fila vazia em timeout nem deixa uma resposta antiga sobrescrever o novo alerta", async () => {
  let concluir!: (resposta: Response) => void;
  const atrasada = new Promise<Response>((resolver) => {
    concluir = resolver;
  });
  const servico = vi
    .fn<typeof fetch>()
    .mockReturnValueOnce(atrasada)
    .mockResolvedValueOnce(Response.json([aberta]));
  await entrar(servico);
  await passar(8000);
  expect(screen.getByText(/Monitoramento interrompido/)).toBeVisible();
  expect(
    screen.queryByText("Nenhuma ocorrência ativa."),
  ).not.toBeInTheDocument();
  expect(servico.mock.calls[0][1]?.signal?.aborted).toBe(true);
  await clicar("Tentar de novo");
  await act(async () => {
    concluir(Response.json([]));
  });
  expect(screen.getByText(/1 ocorrência ativa/)).toBeVisible();
});

it("abre dados somente no detalhe, assume e encerra com motivo sem reter o perfil", async () => {
  let estado = "open";
  const api = await entrar(async (url) => {
    const item = estado === "open" ? aberta : assumida;
    if (url === lista) return Response.json(estado === "closed" ? [] : [item]);
    if (url === detalhe)
      return Response.json({
        ...item,
        ...dados,
        acknowledged_at: estado === "open" ? null : hora,
      });
    estado = url === detalhe + "/acknowledge" ? "acknowledged" : "closed";
    return new Response(null, { status: 204 });
  });
  expect(api).toHaveBeenCalledTimes(2);
  expect(screen.queryByText(dados.name)).not.toBeInTheDocument();
  await clicar("Ver detalhes");
  expect(api).toHaveBeenCalledWith(
    detalhe,
    expect.objectContaining({ cache: "no-store", credentials: "same-origin" }),
  );
  expect(screen.getByText(dados.name)).toBeVisible();
  expect(screen.getByText(/Ligar para o contato:/)).toHaveAttribute(
    "href",
    "tel:" + dados.emergency_phone,
  );
  expect(screen.getByText(/Ligar para o peregrino:/)).toHaveAttribute(
    "href",
    "tel:" + dados.phone,
  );
  expect(
    screen.getByText(/Aceito pelo provedor, sem confirmação/),
  ).toBeVisible();
  expect(screen.getByText(/-22.9, -45.9 · Precisão de 5 m/)).toBeVisible();
  expect(screen.getByText(/Bateria: 0%/)).toBeVisible();
  expect(screen.getByText("Rota provisória.")).toBeVisible();
  await clicar("Assumir ocorrência");
  expect(api).toHaveBeenCalledWith(
    detalhe + "/acknowledge",
    expect.objectContaining({ method: "POST", body: "{}" }),
  );
  expect(screen.getByText(/Assumida por Equipe A/)).toBeVisible();
  expect(
    screen.getByRole("button", { name: "Encerrar ocorrência" }),
  ).toBeDisabled();
  fireEvent.change(screen.getByLabelText("Motivo do encerramento"), {
    target: { value: " Resolvido " },
  });
  await clicar("Encerrar ocorrência");
  expect(api).toHaveBeenCalledWith(
    detalhe + "/close",
    expect.objectContaining({ method: "POST", body: '{"reason":"Resolvido"}' }),
  );
  expect(screen.getByText("Nenhuma ocorrência ativa.")).toBeVisible();
  expect(screen.queryByText(dados.name)).not.toBeInTheDocument();
});

it("trata pedido sem cadastro ou GPS, recarrega após conflito e limpa o atendimento ao expirar", async () => {
  let conflito = false;
  let expirada = false;
  const api = await entrar(async (url) => {
    const item = conflito ? assumida : aberta;
    if (expirada) return Response.json({}, { status: 401 });
    if (url === lista) return Response.json([item]);
    if (url === detalhe)
      return Response.json({
        ...item,
        battery_pct: null,
        contact_status: "no_contact",
        recorded_at: hora,
      });
    conflito = true;
    return Response.json({ message: "Outra pessoa assumiu." }, { status: 409 });
  });
  await clicar("Ver detalhes");
  expect(screen.getByText("Nome não informado")).toBeVisible();
  expect(screen.getByText("Posição indisponível")).toBeVisible();
  expect(screen.queryByRole("link", { name: /Ligar/ })).not.toBeInTheDocument();
  await clicar("Assumir ocorrência");
  expect(screen.getByText("Outra pessoa assumiu.")).toBeVisible();
  expect(screen.getByText("Em atendimento · Equipe A")).toBeVisible();
  await clicar("Ocultar detalhes");
  expirada = true;
  await passar(10000);
  expect(screen.getByLabelText("E-mail")).toBeVisible();
  expect(screen.queryByText(/ref-1/)).not.toBeInTheDocument();
  api.mockClear();
  await passar(20000);
  expect(api).not.toHaveBeenCalled();
});

it("oculta dados do detalhe quando a API deixa de confirmar a ocorrência ativa", async () => {
  const servico = vi
    .fn<typeof fetch>()
    .mockResolvedValueOnce(Response.json([aberta]))
    .mockResolvedValueOnce(Response.json({ ...aberta, ...dados }))
    .mockResolvedValueOnce(Response.json([aberta]))
    .mockResolvedValueOnce(
      Response.json({ message: "Já encerrada." }, { status: 404 }),
    )
    .mockResolvedValueOnce(Response.json({ ...aberta, ...dados }))
    .mockResolvedValueOnce(Response.json([]));
  await entrar(servico);
  await clicar("Ver detalhes");
  expect(screen.getByText(dados.name)).toBeVisible();
  await passar(10000);
  expect(screen.queryByText(dados.name)).not.toBeInTheDocument();
  expect(screen.getByText(/Já encerrada/)).toBeVisible();
  await clicar("Recarregar atendimento");
  expect(screen.getByText(dados.name)).toBeVisible();
  await clicar("Atualizar");
  expect(screen.queryByText(dados.name)).not.toBeInTheDocument();
});

it("distingue a caminhada do SOS e oculta a leitura entre consultas ao vencer", async () => {
  let idade = 598;
  await entrar(async (url) => {
    if (url === lista) return Response.json([assumida]);
    return Response.json({
      ...assumida,
      ...dados,
      provisional: false,
      acknowledged_at: hora,
      walk_position: idade
        ? {
            lat: 0.005,
            lon: 0.015,
            accuracy_m: 8,
            recorded_at: hora,
            age_s: idade,
          }
        : null,
    });
  });
  await clicar("Ver detalhes");
  expect(screen.getByText("Última posição enviada pelo SOS")).toBeVisible();
  expect(
    screen.getByText("Última posição compartilhada na caminhada"),
  ).toBeVisible();
  expect(screen.getByText(/0.005, 0.015 · Precisão de 8 m/)).toBeVisible();
  expect(screen.getByText(/Idade na consulta: 9 min/)).toBeVisible();
  await passar(2000);
  expect(screen.queryByText(/0.005, 0.015/)).not.toBeInTheDocument();
  expect(screen.getByText(/-22.9, -45.9/)).toBeVisible();
  idade = 12;
  await passar(8000);
  expect(screen.getByText(/Idade na consulta: menos de 1 min/)).toBeVisible();
  idade = 0;
  await passar(10000);
  expect(screen.queryByText(/0.005, 0.015/)).not.toBeInTheDocument();
});
