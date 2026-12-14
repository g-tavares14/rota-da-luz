import {
  fireEvent,
  render,
  screen,
  waitFor,
  within,
} from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router";
import { afterEach, it, expect, vi } from "vitest";
import { App } from "../../App";
import { semOcorrencias } from "../../testes/semOcorrencias";

const id = "019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10";
const caminho = "/certificados?fila=pedidos";
const cidades = [
  "mogi-das-cruzes",
  "guararema",
  "santa-branca",
  "paraibuna",
  "redencao-da-serra",
  "taubate",
  "pindamonhangaba",
  "roseira",
  "aparecida",
];
const pedido = {
  id,
  name: "Lúcia de Exemplo",
  mode: "bike",
  status: "in_review",
  cities: cidades.map((city) => ({ city, status: "approved" })),
  reasons: ["Conferir os carimbos após a sincronização."],
  can_approve: true,
};
const url = "/v1/panel/certificates";
const ok = () => new Response(null, { status: 204 });
const lista = (...items: unknown[]) => Response.json({ items });
function abrir(resposta: Response, rota = caminho, ativo = true) {
  vi.stubEnv("VITE_CERTIFICATES", ativo ? "true" : undefined);
  const api = vi
    .fn<typeof fetch>()
    .mockResolvedValueOnce(
      Response.json({ user: { id: "usuaria", name: "Equipe local" } }),
    )
    .mockResolvedValueOnce(resposta);
  vi.stubGlobal("fetch", semOcorrencias(api));
  const usuario = userEvent.setup();
  const tela = render(
    <MemoryRouter initialEntries={[rota]}>
      <App />
    </MemoryRouter>,
  );
  return { usuario, api, tela };
}
afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});
const botao = (nome: string) => screen.getByRole("button", { name: nome });
const motivo = () => screen.getByRole("textbox", { name: "Motivo da decisão" });
function escrever(value: string) {
  fireEvent.change(motivo(), { target: { value } });
}
async function expandir(usuario: ReturnType<typeof userEvent.setup>) {
  await usuario.click(
    await screen.findByRole("button", { name: "Ver pedido de " + pedido.name }),
  );
}

it("mesmo com link direto, a opção desligada mantém só a revisão de carimbos", async () => {
  const { api } = abrir(Response.json([]), caminho, false);
  expect(
    await screen.findByText("Não há carimbos para revisar."),
  ).toBeVisible();
  expect(screen.queryByText("Pedidos de certificado")).not.toBeInTheDocument();
  expect(api).toHaveBeenCalledTimes(2);
  expect(api.mock.calls[1][0]).toBe("/v1/panel/reviews");
});

it("só busca pedidos na fila escolhida e não mostra documentos, contatos ou trilhas", async () => {
  const { usuario, api } = abrir(Response.json([]), "/certificados");
  const abrirPedidos = await screen.findByRole("link", {
    name: "Pedidos de certificado",
  });
  await screen.findByText("Não há carimbos para revisar.");
  expect(api).toHaveBeenCalledTimes(2);
  api.mockResolvedValueOnce(
    lista({
      ...pedido,
      cpf: "segredo",
      phone: "segredo",
      gps: "segredo",
      code: "segredo",
    }),
  );
  await usuario.click(abrirPedidos);
  await screen.findByText(pedido.name);
  expect(screen.queryByText("Taubaté")).not.toBeInTheDocument();
  await expandir(usuario);
  expect(screen.getByText("Bicicleta · Em revisão")).toBeVisible();
  expect(screen.getByText(pedido.reasons[0])).toBeVisible();
  const itens = within(
    screen.getByRole("list", { name: "Passagens da rota" }),
  ).getAllByRole("listitem");
  expect(itens).toHaveLength(9);
  expect(itens[5]).toHaveTextContent("Taubaté Validada");
  expect(screen.queryByText(/segredo/)).not.toBeInTheDocument();
  expect(api).toHaveBeenLastCalledWith(
    url,
    expect.objectContaining({
      method: "GET",
      credentials: "same-origin",
      cache: "no-store",
    }),
  );
  await usuario.click(botao("Fechar pedido de " + pedido.name));
  expect(screen.queryByText("Taubaté")).not.toBeInTheDocument();
});

it.each([
  [
    "Aprovar pedido",
    "Confirmar aprovação",
    "approved",
    "Aprovação registrada.",
    "Aprovado · PDF pendente",
  ],
  [
    "Recusar pedido",
    "Confirmar recusa",
    "rejected",
    "Recusa registrada.",
    "Recusado",
  ],
])(
  "exige motivo e confirmação para %s e não repete a gravação",
  async (acao, confirmar, decision, resultado, situacao) => {
    const { api, usuario } = abrir(lista(pedido));
    await expandir(usuario);
    await usuario.click(botao(acao));
    expect(motivo()).toHaveFocus();
    escrever("   ");
    expect(botao(confirmar)).toBeDisabled();
    escrever("á".repeat(501));
    expect(botao(confirmar)).toBeDisabled();
    expect(screen.getByRole("alert")).toHaveTextContent("500 caracteres");
    escrever("á".repeat(500));
    expect(botao(confirmar)).toBeEnabled();
    await usuario.click(botao("Cancelar"));
    expect(api).toHaveBeenCalledTimes(2);
    await usuario.click(botao(acao));
    expect(motivo()).toHaveValue("");
    escrever("  Conferência manual  ");
    let concluir!: (resposta: Response) => void;
    api
      .mockImplementationOnce(
        () =>
          new Promise((resolve) => {
            concluir = resolve;
          }),
      )
      .mockResolvedValueOnce(lista({ ...pedido, status: decision }));
    await usuario.click(botao(confirmar));
    expect(botao(confirmar)).toBeDisabled();
    expect(botao("Atualizar")).toBeDisabled();
    expect(api).toHaveBeenCalledWith(
      url + "/" + id + "/decision",
      expect.objectContaining({
        method: "POST",
        credentials: "same-origin",
        body: JSON.stringify({ decision, reason: "Conferência manual" }),
      }),
    );
    concluir(ok());
    expect(await screen.findByText("Bicicleta · " + situacao)).toBeVisible();
    expect(screen.getByRole("status")).toHaveTextContent(resultado);
    await expandir(usuario);
    expect(screen.queryByText(acao)).not.toBeInTheDocument();
    expect(api).toHaveBeenCalledTimes(4);
  },
);

it("carimbos não validados bloqueiam aprovação mesmo com uma autorização inconsistente", async () => {
  const { usuario } = abrir(
    lista({
      ...pedido,
      mode: "walk",
      reasons: ["mogi-das-cruzes: falta o carimbo oficial"],
      cities: pedido.cities.map((cidade, i) => ({
        ...cidade,
        status: ["missing", "pending", "rejected"][i] ?? "approved",
      })),
    }),
  );
  await expandir(usuario);
  for (const texto of [
    "A pé · Em revisão",
    "Mogi das Cruzes: falta o carimbo oficial",
    "Sem carimbo",
    "Pendente",
    "Recusada",
  ]) {
    expect(screen.getByText(texto)).toBeVisible();
  }
  expect(botao("Aprovar pedido")).toBeDisabled();
  expect(botao("Recusar pedido")).toBeEnabled();
});

it("a decisão concorrente recarrega a fila sem reaproveitar motivo ou botões", async () => {
  const { api, usuario } = abrir(lista(pedido));
  await expandir(usuario);
  await usuario.click(botao("Recusar pedido"));
  escrever("motivo temporário");
  api
    .mockResolvedValueOnce(
      Response.json({ message: "ignorar" }, { status: 409 }),
    )
    .mockResolvedValueOnce(lista({ ...pedido, status: "issued", reasons: [] }));
  await usuario.click(botao("Confirmar recusa"));
  expect(await screen.findByRole("alert")).toHaveTextContent("O pedido mudou.");
  expect(
    await screen.findByText("Bicicleta · Emitido para teste"),
  ).toBeVisible();
  expect(screen.queryByText("motivo temporário")).not.toBeInTheDocument();
  await expandir(usuario);
  expect(screen.queryByText("Recusar pedido")).not.toBeInTheDocument();
  expect(screen.queryByText("Motivos da revisão")).not.toBeInTheDocument();
});

it("requer autorização do servidor e permite atualizar sem vazar mensagens internas", async () => {
  const { usuario, api } = abrir(
    Response.json({ message: "não exibir" }, { status: 403 }),
  );
  expect(await screen.findByRole("alert")).toHaveTextContent(
    "Apenas revisores autorizados",
  );
  expect(screen.queryByText(/não exibir/)).not.toBeInTheDocument();
  api
    .mockResolvedValueOnce(Response.json({}, { status: 500 }))
    .mockResolvedValueOnce(lista());
  await usuario.click(botao("Atualizar"));
  expect(await screen.findByRole("alert")).toHaveTextContent(
    "Não foi possível consultar",
  );
  await usuario.click(botao("Atualizar"));
  expect(
    await screen.findByText("Nenhum pedido de certificado."),
  ).toBeVisible();
});

it.each([
  [200, "Não foi possível confirmar"],
  [403, "não tem permissão"],
  [422, "não foi aceita"],
  [503, "Não foi possível confirmar"],
])("reconfere sem reenviar após %i", async (status, mensagem) => {
  const { api, usuario } = abrir(lista({ ...pedido, can_approve: false }));
  await expandir(usuario);
  expect(botao("Aprovar pedido")).toBeDisabled();
  await usuario.click(botao("Recusar pedido"));
  escrever("Conferido");
  api
    .mockResolvedValueOnce(Response.json({ message: "não exibir" }, { status }))
    .mockResolvedValueOnce(lista());
  await usuario.click(botao("Confirmar recusa"));
  expect(await screen.findByRole("alert")).toHaveTextContent(mensagem);
  expect(
    await screen.findByText("Nenhum pedido de certificado."),
  ).toBeVisible();
  expect(api).toHaveBeenCalledTimes(4);
});

it("sessão expirada redireciona para o login sem guardar dados do pedido", async () => {
  const { api, usuario } = abrir(lista(pedido));
  await expandir(usuario);
  api.mockResolvedValueOnce(Response.json({}, { status: 401 }));
  await usuario.click(botao("Atualizar"));
  expect(await screen.findByLabelText("E-mail")).toBeVisible();
  expect(screen.queryByText(pedido.name)).not.toBeInTheDocument();
});

it("aborta a confirmação na saída e ignora respostas atrasadas", async () => {
  const { usuario, api, tela } = abrir(lista(pedido));
  await expandir(usuario);
  await usuario.click(botao("Aprovar pedido"));
  escrever("Conferido");
  let concluir!: (resposta: Response) => void;
  api.mockImplementationOnce(
    () =>
      new Promise((resolve) => {
        concluir = resolve;
      }),
  );
  await usuario.click(botao("Confirmar aprovação"));
  const sinal = api.mock.calls[2][1]?.signal;
  expect(sinal?.aborted).toBe(false);
  tela.unmount();
  expect(sinal?.aborted).toBe(true);
  concluir(ok());
  await waitFor(() => expect(api).toHaveBeenCalledTimes(3));
});
