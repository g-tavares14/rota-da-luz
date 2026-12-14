import {
  act,
  fireEvent,
  render,
  screen,
  waitFor,
  within,
} from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router";
import { afterEach, expect, it, vi } from "vitest";
import { App } from "../../App";
import { semOcorrencias } from "../../testes/semOcorrencias";

const id = "7ba28fd9-5602-4d03-9362-a9ac490639da";
const outro = "89857a6e-2711-4e11-ae76-cbe85199cc95";
const aviso = {
  id,
  kind: "weather",
  title: "Chuva",
  message: "<b>Espere.</b>",
  stages: [5, 6],
  published_at: "2026-12-14T15:00:00Z",
  expires_at: "2026-12-14T23:00:00Z",
};
const lista = {
  route_version: 12,
  stages: [
    { number: 3, start_town: "A", end_town: "B" },
    { number: 5, start_town: "B", end_town: "C" },
    { number: 6, start_town: "C", end_town: "D" },
  ],
  notices: [],
};

function abrir(
  inicial: Response = Response.json(lista),
  agora = "2026-12-14T15:00:00Z",
) {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date(agora));
  vi.spyOn(crypto, "randomUUID")
    .mockReturnValueOnce(id)
    .mockReturnValueOnce(outro);
  const api = vi
    .fn<typeof fetch>()
    .mockResolvedValueOnce(
      Response.json({ user: { id: "teste", name: "Equipe local" } }),
    )
    .mockResolvedValueOnce(inicial);
  vi.stubGlobal("fetch", semOcorrencias(api));
  const usuario = userEvent.setup();
  render(
    <MemoryRouter initialEntries={["/avisos"]}>
      <App />
    </MemoryRouter>,
  );
  return { api, usuario };
}

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

const publicar = () => screen.getByRole("button", { name: "Publicar aviso" });
const prazo = () => screen.getByLabelText(/Vale até/);
const escrever = (campo: HTMLElement, valor: string) =>
  fireEvent.change(campo, { target: { value: valor } });

async function preencher(usuario: ReturnType<typeof userEvent.setup>) {
  await usuario.click(await screen.findByText("Clima"));
  await usuario.click(screen.getByLabelText(/6\. C → D/));
  await usuario.click(screen.getByLabelText(/5\. B → C/));
  escrever(screen.getByLabelText("Título"), "  Chuva  ");
  escrever(screen.getByLabelText("Mensagem"), " " + aviso.message + " ");
  await usuario.click(screen.getByText("Hoje às 20h"));
}

it("usa somente a rota vigente, mostra uma prévia em texto simples e aguarda confirmação", async () => {
  const { api, usuario } = abrir();
  const titulo = await screen.findByLabelText("Título");
  expect(titulo).toHaveValue("");
  expect(screen.getByLabelText("Mensagem")).toHaveValue("");
  expect(prazo()).toHaveValue("");
  expect(screen.getByText(/Não inclua dados pessoais/)).toBeVisible();
  expect(
    screen.queryByText(/peregrinos|SMS|entregue/i, { selector: "form *" }),
  ).not.toBeInTheDocument();
  expect(publicar()).toBeDisabled();
  await preencher(usuario);
  const previa = within(screen.getByRole("region", { name: "Prévia" }));
  expect(previa.getByText("Clima · Etapas 5 e 6")).toBeVisible();
  expect(previa.getByText(aviso.message)).toBeVisible();
  expect(previa.getByText("Até 14/12/2026, 20:00 (Brasília)")).toBeVisible();
  let concluir!: (resposta: Response) => void;
  api
    .mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          concluir = resolve;
        }),
    )
    .mockResolvedValueOnce(Response.json({ ...lista, notices: [aviso] }));
  await usuario.dblClick(publicar());
  expect(api).toHaveBeenCalledTimes(3);
  const [url, opcoes] = api.mock.calls[2];
  expect(url).toBe("/v1/panel/notices");
  expect(opcoes).toMatchObject({
    method: "POST",
    cache: "no-store",
    credentials: "same-origin",
    headers: { "Content-Type": "application/json" },
  });
  expect(JSON.parse(String(opcoes?.body))).toEqual({
    id,
    route_version: 12,
    kind: "weather",
    stages: [5, 6],
    title: aviso.title,
    message: aviso.message,
    expires_at: "2026-12-14T20:00:00-03:00",
  });
  expect(publicar()).toBeDisabled();
  expect(titulo).toBeDisabled();
  expect(screen.queryByText("Aviso publicado.")).not.toBeInTheDocument();
  concluir(Response.json({ id, active: true }, { status: 201 }));
  expect(await screen.findByText("Aviso publicado.")).toBeVisible();
  expect(await screen.findByText("Ativos agora · 1")).toBeVisible();
  expect(screen.getByText(aviso.message)).toBeVisible();
  expect(screen.getByLabelText("Título")).toHaveValue("");
  expect(screen.getByText("Clima")).toHaveAttribute("aria-pressed", "false");
});

it("valida caracteres Unicode após aparar espaços, intervalo de sete dias e todas as etapas atuais", async () => {
  const { usuario, api } = abrir();
  await preencher(usuario);
  const titulo = screen.getByLabelText("Título");
  const texto = screen.getByLabelText("Mensagem");
  escrever(titulo, "  ");
  expect(publicar()).toBeDisabled();
  escrever(titulo, "🌦".repeat(81));
  expect(titulo).toBeInvalid();
  escrever(titulo, "  " + "🌦".repeat(80) + " ");
  escrever(texto, "a".repeat(161));
  expect(texto).toBeInvalid();
  expect(publicar()).toBeDisabled();
  escrever(texto, " " + "é".repeat(160));
  expect(publicar()).toBeEnabled();
  escrever(prazo(), "2026-12-14T12:00");
  expect(publicar()).toBeDisabled();
  escrever(prazo(), "2026-12-21T12:01");
  expect(publicar()).toBeDisabled();
  escrever(prazo(), "2026-12-21T12:00");
  await usuario.click(screen.getByLabelText("Todas"));
  await usuario.click(screen.getByLabelText("Todas"));
  expect(publicar()).toBeDisabled();
  await usuario.click(screen.getByLabelText("Todas"));
  await usuario.click(screen.getByLabelText(/3\. A → B/));
  await usuario.click(screen.getByLabelText("Todas"));
  await usuario.click(screen.getByText("Trecho fechado"));
  api.mockResolvedValueOnce(
    Response.json({ message: "Prazo recusado." }, { status: 422 }),
  );
  await usuario.click(publicar());
  expect(await screen.findByRole("alert")).toHaveTextContent("Prazo recusado.");
  expect(JSON.parse(String(api.mock.calls[2][1]?.body))).toMatchObject({
    kind: "closure",
    stages: [3, 5, 6],
    expires_at: "2026-12-21T12:00:00-03:00",
  });
});

it("não oferece hoje depois das 20h de Brasília e calcula amanhã na virada de ano", async () => {
  const { usuario } = abrir(undefined, "2027-01-01T01:30:00Z");
  await usuario.click(await screen.findByText("Amanhã às 8h"));
  expect(screen.queryByText("Hoje às 20h")).not.toBeInTheDocument();
  expect(prazo()).toHaveValue("2027-01-01T08:00");
});

it("repete o mesmo UUID e prazo após resposta perdida, sem anunciar como ativo um aviso vencido", async () => {
  const { usuario, api } = abrir();
  await preencher(usuario);
  api
    .mockRejectedValueOnce(new TypeError())
    .mockResolvedValueOnce(Response.json({ id, active: false }))
    .mockResolvedValueOnce(Response.json(lista));
  await usuario.click(publicar());
  expect(await screen.findByRole("alert")).toHaveTextContent(
    /confirmar a publicação/,
  );
  vi.setSystemTime(new Date("2026-12-14T23:00:00Z"));
  fireEvent(document, new Event("visibilitychange"));
  expect(screen.queryByText("Hoje às 20h")).not.toBeInTheDocument();
  await usuario.click(screen.getByText("Tentar publicar de novo"));
  expect(await screen.findByText("O aviso já não está ativo.")).toBeVisible();
  expect(screen.queryByText("Aviso publicado.")).not.toBeInTheDocument();
  expect(api.mock.calls[3][1]?.body).toEqual(api.mock.calls[2][1]?.body);
  expect(api).toHaveBeenLastCalledWith(
    "/v1/panel/notices",
    expect.objectContaining({ method: "GET" }),
  );
});

it("editar após um erro abre outro pedido; conflito exige conferir as etapas sem perder o texto", async () => {
  const { usuario, api } = abrir();
  await preencher(usuario);
  api
    .mockResolvedValueOnce(Response.json({}, { status: 503 }))
    .mockResolvedValueOnce(Response.json({}, { status: 409 }))
    .mockResolvedValueOnce(
      Response.json({
        ...lista,
        route_version: 13,
        stages: [{ number: 5, start_town: "Novo", end_town: "Fim" }],
      }),
    );
  await usuario.click(publicar());
  await usuario.click(await screen.findByText("Desvio"));
  await usuario.click(publicar());
  const etapa = await screen.findByLabelText(/5\. Novo → Fim/);
  expect(screen.getByRole("alert")).toHaveTextContent(/Confira as etapas/);
  expect(etapa).not.toBeChecked();
  expect(publicar()).toBeDisabled();
  expect(screen.getByLabelText("Título")).toHaveValue("  Chuva  ");
  expect(JSON.parse(String(api.mock.calls[2][1]?.body)).id).toEqual(id);
  expect(JSON.parse(String(api.mock.calls[3][1]?.body))).toMatchObject({
    id: outro,
    kind: "detour",
  });
  await usuario.click(etapa);
  expect(publicar()).toBeEnabled();
});

it("exige confirmação para encerrar e mantém o aviso se o pedido falhar", async () => {
  const { api, usuario } = abrir(Response.json({ ...lista, notices: [aviso] }));
  api
    .mockResolvedValueOnce(
      Response.json({ message: "Tente depois." }, { status: 500 }),
    )
    .mockResolvedValueOnce(new Response(null, { status: 204 }))
    .mockResolvedValueOnce(Response.json(lista));
  const fechar = () => screen.getByRole("button", { name: "Encerrar Chuva" });
  await screen.findByText("Chuva");
  await usuario.click(fechar());
  await usuario.click(screen.getByText("Cancelar"));
  expect(api).toHaveBeenCalledTimes(2);
  await usuario.click(fechar());
  await usuario.click(screen.getByText("Confirmar encerramento"));
  expect(await screen.findByRole("alert")).toHaveTextContent("Tente depois.");
  expect(screen.getByText("Chuva")).toBeVisible();
  await usuario.click(screen.getByText("Confirmar encerramento"));
  expect(await screen.findByText("Nenhum aviso ativo.")).toBeVisible();
  expect(api).toHaveBeenCalledWith(
    "/v1/panel/notices/" + id + "/close",
    expect.objectContaining({ method: "POST", body: "{}" }),
  );
  expect(screen.queryByText("Chuva")).not.toBeInTheDocument();
});

it("retira avisos vencidos ao voltar à aba e permite recarregar depois de erro", async () => {
  const { api, usuario } = abrir(
    Response.json({ message: "Rota não publicada." }, { status: 404 }),
  );
  expect(await screen.findByRole("alert")).toHaveTextContent(
    "Rota não publicada.",
  );
  expect(screen.queryByText("Nenhum aviso ativo.")).not.toBeInTheDocument();
  api.mockResolvedValueOnce(Response.json({ ...lista, notices: [aviso] }));
  await usuario.click(screen.getByText("Atualizar"));
  expect(await screen.findByText("Chuva")).toBeVisible();
  vi.setSystemTime(new Date(aviso.expires_at));
  fireEvent(document, new Event("visibilitychange"));
  expect(screen.getByText("Nenhum aviso ativo.")).toBeVisible();
});

it("descarta aviso e rascunho e volta ao login se a sessão expirar no envio", async () => {
  const { api, usuario } = abrir(Response.json({ ...lista, notices: [aviso] }));
  await preencher(usuario);
  api.mockResolvedValueOnce(Response.json({}, { status: 401 }));
  await usuario.click(publicar());
  expect(await screen.findByLabelText("E-mail")).toBeVisible();
  expect(screen.queryByLabelText("Mensagem")).not.toBeInTheDocument();
  expect(screen.queryByText(aviso.message)).not.toBeInTheDocument();
});

it("cancela a escrita pendente ao sair e descarta uma resposta atrasada", async () => {
  const { api, usuario } = abrir();
  let concluir!: (resposta: Response) => void;
  await preencher(usuario);
  api
    .mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          concluir = resolve;
        }),
    )
    .mockResolvedValueOnce(new Response(null, { status: 204 }));
  await usuario.click(publicar());
  const sinal = api.mock.calls[2][1]?.signal;
  await usuario.click(screen.getByLabelText("Sair do painel"));
  await waitFor(() => expect(sinal?.aborted).toBe(true));
  await act(async () => concluir(Response.json({ id, active: true })));
  expect(await screen.findByLabelText("E-mail")).toBeVisible();
  expect(screen.queryByText("Aviso publicado.")).not.toBeInTheDocument();
  expect(api).toHaveBeenCalledTimes(4);
});
