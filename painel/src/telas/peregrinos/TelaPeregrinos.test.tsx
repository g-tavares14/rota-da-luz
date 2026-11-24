import { screen, within } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { peregrinos } from "../../dados/peregrinos";
import { abrirEm } from "../../testes/renderizar";
import { listaEmCsv } from "./exportar";

function linhas() {
  const tabela = screen.getByRole("table");
  return within(tabela).getAllByRole("row").slice(1);
}

function nomes() {
  return linhas().map(
    (l) => within(l).getAllByRole("cell")[0].firstChild!.textContent,
  );
}

describe("peregrinos", () => {
  it("lista quem precisa de atenção primeiro", () => {
    abrirEm("/peregrinos");
    expect(
      screen.getByRole("heading", { level: 1, name: "Peregrinos" }),
    ).toBeInTheDocument();
    expect(nomes().slice(0, 3)).toEqual([
      "Ana Paula Ribeiro",
      "João Pedro Alves",
      "Luiz Carlos Prado",
    ]);
    expect(linhas()).toHaveLength(10);
    expect(screen.getByRole("status")).toHaveTextContent("Mostrando 10 de 169");
  });

  it("mostra a situação em texto, não só em cor", () => {
    abrirEm("/peregrinos");
    const ana = linhas()[0];
    expect(within(ana).getByText("SOS ativo")).toBeInTheDocument();
    expect(within(ana).getByText("4/9")).toBeInTheDocument();
    expect(
      within(ana).getByRole("link", { name: "Abrir Ana Paula Ribeiro" }),
    ).toHaveAttribute("href", "/ocorrencias");
  });

  it("filtra pela situação", async () => {
    const { usuario } = abrirEm("/peregrinos");
    const grupo = screen.getByRole("group", { name: "Filtrar por situação" });
    const comAlerta = within(grupo).getByRole("button", {
      name: "Com alerta · 3",
    });
    await usuario.click(comAlerta);
    expect(comAlerta).toHaveAttribute("aria-pressed", "true");
    expect(nomes()).toEqual([
      "Ana Paula Ribeiro",
      "João Pedro Alves",
      "Luiz Carlos Prado",
    ]);

    await usuario.click(
      within(grupo).getByRole("button", { name: "Chegaram · 41" }),
    );
    expect(nomes()).toEqual(["Rafael Nunes", "Grupo Paróquia São José"]);
    expect(screen.getByRole("status")).toHaveTextContent("Mostrando 2 de 41");
  });

  it("filtra pela etapa", async () => {
    const { usuario } = abrirEm("/peregrinos");
    await usuario.selectOptions(
      screen.getByLabelText("Etapa"),
      "4 · Paraibuna → Redenção da Serra",
    );
    expect(nomes()).toEqual(["Ana Paula Ribeiro", "Carlos Eduardo Dias"]);
  });

  it("busca por nome sem ligar para acento e por final do celular", async () => {
    const { usuario } = abrirEm("/peregrinos");
    const busca = screen.getByLabelText(
      "Buscar por nome, celular ou documento",
    );
    await usuario.type(busca, "joao");
    expect(nomes()).toEqual(["João Pedro Alves"]);

    await usuario.clear(busca);
    await usuario.type(busca, "1234-567");
    expect(nomes()).toEqual(["Ana Paula Ribeiro"]);
  });

  it("avisa quando nada combina", async () => {
    const { usuario } = abrirEm("/peregrinos");
    await usuario.type(
      screen.getByLabelText("Buscar por nome, celular ou documento"),
      "ninguém com esse nome",
    );
    expect(
      screen.getByText("Nenhum peregrino encontrado com esses filtros."),
    ).toBeInTheDocument();
  });

  it("exporta o que está na tela", async () => {
    const criar = vi.fn(() => "blob:lista");
    const revogar = vi.fn();
    vi.stubGlobal("URL", {
      ...URL,
      createObjectURL: criar,
      revokeObjectURL: revogar,
    });
    const clicar = vi
      .spyOn(HTMLAnchorElement.prototype, "click")
      .mockImplementation(() => {});
    const { usuario } = abrirEm("/peregrinos");
    await usuario.click(screen.getByRole("button", { name: "Exportar lista" }));
    expect(criar).toHaveBeenCalledOnce();
    expect(clicar).toHaveBeenCalledOnce();
    expect(revogar).toHaveBeenCalledWith("blob:lista");
    vi.unstubAllGlobals();
    clicar.mockRestore();
  });
});

describe("lista em CSV", () => {
  it("usa ponto e vírgula, aspas quando precisa e não leva celular nem documento", () => {
    const csv = listaEmCsv(peregrinos.slice(0, 2));
    const [cabecalho, ana] = csv.split("\r\n");
    expect(cabecalho).toBe(
      "Peregrino;Como;Onde está;Trecho;Último sinal;Meio;Carimbos;Situação",
    );
    expect(ana).toBe(
      "Ana Paula Ribeiro;A pé;Etapa 4 · km 14,6;Paraibuna → Redenção;14:38;por SMS;4/9;SOS ativo",
    );
    expect(csv).not.toContain("12991234567");
    expect(
      listaEmCsv([{ ...peregrinos[0], nome: 'Ana "Paulinha"; R.' }]),
    ).toContain('"Ana ""Paulinha""; R."');
  });
});
