import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router";
import { afterEach, expect, it, vi } from "vitest";
import { App } from "./App";
import { semOcorrencias } from "./testes/semOcorrencias";
import * as csv from "./telas/peregrinos/exportar";

const equipe = { user: { id: "equipe", name: "Luiza Silva" } };
const resumo = {
  pending: 2,
  points: 3,
  pilgrims: 10,
  tests: 4,
  official: 1,
  approved: 1,
  rejected: 0,
};
const dia = "2026-12-10T15:00:00Z";
function resposta(dados: unknown, status = 200) {
  return new Response(JSON.stringify(dados), { status });
}
function abrir(rota: string, ...respostas: Response[]) {
  const api = vi.fn<typeof fetch>();
  for (const r of respostas) api.mockResolvedValueOnce(r);
  vi.stubGlobal("fetch", semOcorrencias(api));
  const usuario = userEvent.setup();
  render(
    <MemoryRouter initialEntries={[rota]}>
      <App />
    </MemoryRouter>,
  );
  return { api, usuario };
}

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

it("protege as páginas, confirma o SMS e encerra o acesso", async () => {
  const desafio = {
    verification_id: "codigo",
    masked_destination: "***1234",
    resend_at: dia,
  };
  const { usuario, api } = abrir(
    "/pontos",
    resposta({}, 401),
    resposta({ message: "Credenciais inválidas" }, 401),
    resposta(desafio),
    resposta(desafio),
    resposta(equipe),
    resposta(resumo),
    new Response(null, { status: 204 }),
  );
  await usuario.type(
    await screen.findByLabelText("E-mail"),
    "teste@example.org",
  );
  await usuario.type(screen.getByLabelText("Senha"), "segredo do teste");
  const entrar = screen.getByRole("button", { name: "Entrar" });
  await usuario.click(entrar);
  expect(await screen.findByRole("alert")).toHaveTextContent(
    "Credenciais inválidas",
  );
  await usuario.click(entrar);
  const reenviar = await screen.findByRole("button", {
    name: "Reenviar código",
  });
  await waitFor(() => expect(reenviar).toBeEnabled());
  await usuario.click(reenviar);
  await usuario.type(screen.getByLabelText(/Código enviado/), "001122");
  await usuario.click(screen.getByText("Confirmar código"));
  expect(await screen.findByText("2 para revisar")).toBeVisible();
  expect(api).toHaveBeenCalledWith(
    "/v1/panel/login/confirmation",
    expect.objectContaining({
      body: JSON.stringify({ verification_id: "codigo", code: "001122" }),
    }),
  );
  expect(screen.getByText("Luiza Silva")).toBeVisible();
  await usuario.click(screen.getByLabelText("Sair do painel"));
  expect(await screen.findByLabelText("E-mail")).toHaveValue("");
  expect(api).toHaveBeenLastCalledWith(
    "/v1/panel/logout",
    expect.objectContaining({ method: "POST" }),
  );
});

it("edita o raio com a versão do pacote e refaz a consulta", async () => {
  const ponto = {
    id: "p",
    name: "Centro",
    town: "Destino",
    lat: -23,
    lon: -46,
    radius: 100,
    version: 5,
    provisional: true,
  };
  const { usuario, api } = abrir(
    "/pontos",
    resposta(equipe),
    resposta([ponto]),
    resposta({ message: "Versão antiga" }, 409),
    new Response(null, { status: 204 }),
    resposta([{ ...ponto, version: 6, radius: 85 }]),
  );
  const raio = await screen.findByLabelText("Raio (m)");
  await usuario.clear(raio);
  await usuario.type(raio, "85");
  await usuario.click(screen.getByText("Salvar ponto"));
  expect(await screen.findByRole("alert")).toHaveTextContent("Versão antiga");
  await usuario.click(screen.getByText("Salvar ponto"));
  expect(await screen.findByText(/Pacote v6/)).toBeVisible();
  expect(api).toHaveBeenCalledWith(
    "/v1/panel/points/p",
    expect.objectContaining({
      method: "PUT",
      body: JSON.stringify({ version: 5, lat: -23, lon: -46, radius: 85 }),
    }),
  );
});

it.each([
  ["Aprovar", "approved"],
  ["Recusar", "rejected"],
])("exige motivo para %s", async (botao, decision) => {
  const caso = {
    id: "s1",
    name: "Ana",
    town: "Destino",
    recorded_at: dia,
    method: "manual",
    manual_code: "001200",
    accuracy_m: null,
    provisional: true,
    mode: "bike",
  };
  const { usuario, api } = abrir(
    "/certificados",
    resposta(equipe),
    resposta([caso]),
    new Response(null, { status: 204 }),
    resposta([]),
  );
  const decidir = await screen.findByText(botao);
  expect(decidir).toBeDisabled();
  await usuario.type(screen.getByLabelText("Motivo da decisão"), "Conferido");
  await usuario.click(decidir);
  expect(
    await screen.findByText("Não há carimbos para revisar."),
  ).toBeVisible();
  expect(api).toHaveBeenCalledWith(
    "/v1/panel/reviews/s1",
    expect.objectContaining({
      body: JSON.stringify({ decision, reason: "Conferido" }),
    }),
  );
});

it("exporta em um único pedido com a busca e o CSV protegido da API", async () => {
  const registro = {
    id: "1",
    name: "=Ana",
    mode: "walk",
    created_at: dia,
    tests: 1,
    official: 0,
  };
  const baixar = vi.spyOn(csv, "baixarCsv").mockImplementation(() => {});
  const exportacao = new Response(
    `\ufeffPeregrino;Modalidade\r\n"'=Ana";A pé`,
    {
      headers: { "Content-Type": "text/csv; charset=utf-8" },
    },
  );
  const arquivo = await exportacao.clone().blob();
  const { usuario, api } = abrir(
    "/peregrinos",
    resposta(equipe),
    resposta([]),
    resposta([registro]),
    exportacao,
  );
  await usuario.type(await screen.findByLabelText("Nome do peregrino"), "Ana");
  await usuario.click(screen.getByText("Buscar"));
  expect(await screen.findByText("=Ana")).toBeVisible();
  await usuario.click(screen.getByText("Exportar CSV"));
  await waitFor(() => expect(baixar).toHaveBeenCalledTimes(1));
  expect(baixar).toHaveBeenCalledWith(
    "peregrinos.csv",
    expect.objectContaining({ size: arquivo.size, type: arquivo.type }),
  );
  const salvo = baixar.mock.calls[0]![1] as Blob;
  expect(await salvo.arrayBuffer()).toEqual(await arquivo.arrayBuffer());
  expect(api).toHaveBeenCalledTimes(4);
  expect(api).toHaveBeenLastCalledWith(
    "/v1/panel/pilgrims.csv?q=Ana",
    expect.objectContaining({
      credentials: "same-origin",
      cache: "no-store",
      method: "GET",
    }),
  );
});

it("não salva CSV incompleto e permite uma nova tentativa", async () => {
  const baixar = vi.spyOn(csv, "baixarCsv").mockImplementation(() => {});
  const parcial = new Response("Peregrino;", {
    headers: { "Content-Type": "text/csv" },
  });
  vi.spyOn(parcial, "blob").mockRejectedValue(new TypeError("interrompida"));
  const { usuario } = abrir(
    "/peregrinos",
    resposta(equipe),
    resposta([{ id: "1", name: "Ana", created_at: dia }]),
    parcial,
    resposta({ message: "Ocupado" }, 503),
    resposta({}, 401),
  );
  await screen.findByText("Ana");
  const botao = screen.getByText("Exportar CSV");
  await usuario.click(botao);
  expect(await screen.findByRole("alert")).toHaveTextContent(
    "Verifique a conexão",
  );
  await usuario.click(botao);
  expect(await screen.findByRole("alert")).toHaveTextContent("Ocupado");
  await usuario.click(botao);
  expect(await screen.findByLabelText("E-mail")).toBeVisible();
  expect(baixar).not.toHaveBeenCalled();
});
