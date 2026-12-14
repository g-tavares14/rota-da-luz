import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router";
import { afterEach, expect, it, vi } from "vitest";
import { App } from "./App";
import { semOcorrencias } from "./testes/semOcorrencias";

afterEach(() => vi.unstubAllGlobals());

it("navega entre ocorrências e avisos reais sem usar as prévias", async () => {
  const api = vi
    .fn<typeof fetch>()
    .mockResolvedValueOnce(
      Response.json({ user: { id: "teste", name: "Equipe atual" } }),
    )
    .mockResolvedValueOnce(
      Response.json({
        route_version: 1,
        stages: [{ number: 3, start_town: "A", end_town: "B" }],
        notices: [],
      }),
    );
  vi.stubGlobal("fetch", semOcorrencias(api));
  const usuario = userEvent.setup();
  render(
    <MemoryRouter initialEntries={["/ocorrencias"]}>
      <App />
    </MemoryRouter>,
  );

  const menu = within(await screen.findByRole("navigation"));
  expect(menu.getByText("Equipe atual")).toBeVisible();
  expect(menu.getByRole("link", { name: "Ocorrências" })).toHaveAttribute(
    "aria-current",
    "page",
  );
  expect(await screen.findByText("Nenhuma ocorrência ativa.")).toBeVisible();
  expect(screen.queryByRole("link", { name: /Ligar/ })).not.toBeInTheDocument();

  await usuario.click(menu.getByRole("link", { name: "Avisos" }));
  expect(await screen.findByText("Nenhum aviso ativo.")).toBeVisible();
  expect(screen.getByRole("button", { name: "Publicar aviso" })).toBeDisabled();
  expect(screen.queryByText(/Tempestade à tarde|SMS/)).not.toBeInTheDocument();
  expect(api.mock.calls.map(([url]) => url)).toEqual([
    "/v1/panel/me",
    "/v1/panel/notices",
  ]);
});

it("uma rota desconhecida leva ao resumo real e uma sessão vencida volta ao login", async () => {
  const api = vi
    .fn<typeof fetch>()
    .mockResolvedValueOnce(
      Response.json({ user: { id: "teste", name: "Equipe atual" } }),
    )
    .mockResolvedValueOnce(
      Response.json({
        pending: 13,
        points: 3,
        pilgrims: 8,
        tests: 0,
        official: 1,
        approved: 1,
        rejected: 0,
      }),
    )
    .mockResolvedValueOnce(Response.json({}, { status: 401 }));
  vi.stubGlobal("fetch", semOcorrencias(api));
  const usuario = userEvent.setup();
  render(
    <MemoryRouter initialEntries={["/nao-existe"]}>
      <App />
    </MemoryRouter>,
  );

  expect(await screen.findByText("13 para revisar")).toBeVisible();
  await usuario.click(screen.getByRole("link", { name: /Abrir fila/ }));
  expect(await screen.findByLabelText("E-mail")).toBeVisible();
  expect(screen.queryByRole("navigation")).not.toBeInTheDocument();
  expect(api.mock.calls.map(([url]) => url)).toEqual([
    "/v1/panel/me",
    "/v1/panel/overview",
    "/v1/panel/reviews",
  ]);
});
