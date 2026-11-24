import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { abrirEm } from "../../testes/renderizar";

function detalhe() {
  return screen.getByRole("region", {
    name: /Redenção|Roseira|Mogi|Aparecida/,
  });
}

describe("pontos de carimbo", () => {
  it("lista os nove painéis, de Mogi a Aparecida", () => {
    abrirEm("/pontos");
    const tabela = screen.getByRole("table");
    const linhas = within(tabela).getAllByRole("row").slice(1);
    expect(linhas).toHaveLength(9);
    expect(linhas[0]).toHaveTextContent("1 · Mogi das Cruzes");
    expect(linhas[8]).toHaveTextContent("9 · Aparecida");
    expect(linhas[4]).toHaveTextContent("QR danificado");
    expect(linhas[7]).toHaveTextContent("Revisar área");
  });

  it("abre com o ponto que tem problema escolhido", () => {
    abrirEm("/pontos");
    const escolhido = screen
      .getAllByRole("row")
      .find((l) => l.getAttribute("aria-current") === "true")!;
    expect(escolhido).toHaveTextContent("5 · Redenção da Serra");
    const painel = detalhe();
    expect(
      within(painel).getByRole("heading", { name: "Redenção da Serra" }),
    ).toBeInTheDocument();
    expect(within(painel).getByText("Danificado")).toBeInTheDocument();
    expect(
      within(painel).getByRole("button", { name: "200 m" }),
    ).toHaveAttribute("aria-pressed", "true");
  });

  it("troca a área e o desenho acompanha; cancelar volta", async () => {
    const { usuario } = abrirEm("/pontos");
    const painel = detalhe();
    await usuario.click(within(painel).getByRole("button", { name: "300 m" }));
    expect(
      within(painel).getByText(
        "Quem passar a até 300 m do painel ganha o carimbo sozinho.",
      ),
    ).toBeInTheDocument();
    expect(
      within(painel).getByRole("img", { name: /círculo de 300 m/ }),
    ).toBeInTheDocument();

    await usuario.click(
      within(painel).getByRole("button", { name: "Cancelar" }),
    );
    expect(
      within(painel).getByRole("button", { name: "200 m" }),
    ).toHaveAttribute("aria-pressed", "true");
  });

  it("escolher outro ponto mostra os dados dele", async () => {
    const { usuario } = abrirEm("/pontos");
    await usuario.click(screen.getByRole("button", { name: /8 · Roseira/ }));
    const painel = detalhe();
    expect(
      within(painel).getByRole("heading", { name: "Roseira" }),
    ).toBeInTheDocument();
    expect(
      within(painel).getByText(/a área automática pode estar pequena/),
    ).toBeInTheDocument();
    expect(
      within(painel).getByRole("button", { name: "100 m" }),
    ).toHaveAttribute("aria-pressed", "true");
  });

  it("um ponto com área fora das sugestões não marca nenhum botão", async () => {
    const { usuario } = abrirEm("/pontos");
    await usuario.click(screen.getByRole("button", { name: /9 · Aparecida/ }));
    const painel = detalhe();
    expect(
      within(painel).getByRole("img", { name: /250 m/ }),
    ).toBeInTheDocument();
    expect(
      within(painel).queryAllByRole("button", { pressed: true }),
    ).toHaveLength(0);
  });

  it("salvar avisa que ainda não grava", async () => {
    const { usuario } = abrirEm("/pontos");
    await usuario.click(
      screen.getByRole("button", { name: "Salvar alterações" }),
    );
    expect(screen.getByRole("status")).toHaveTextContent(
      "Salvo só nesta página",
    );
  });
});
