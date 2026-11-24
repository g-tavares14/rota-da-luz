import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { abrirEm } from "../testes/renderizar";

describe("menu do painel", () => {
  it("mostra as seis áreas com contadores legíveis por leitor de tela", () => {
    abrirEm("/peregrinos");
    const menu = screen.getByRole("navigation", { name: "Menu do painel" });
    const links = within(menu)
      .getAllByRole("link")
      .map((l) => l.textContent);
    expect(links).toEqual([
      "Visão geral",
      "Ocorrências11 SOS ativo",
      "Peregrinos",
      "Certificados33 para revisar",
      "Avisos",
      "Pontos de carimbo",
      "",
    ]);
    expect(
      within(menu).getByRole("link", { name: "Sair do painel" }),
    ).toBeInTheDocument();
  });

  it("marca a página aberta", () => {
    abrirEm("/peregrinos");
    const menu = screen.getByRole("navigation", { name: "Menu do painel" });
    expect(
      within(menu).getByRole("link", { name: "Peregrinos" }),
    ).toHaveAttribute("aria-current", "page");
    expect(
      within(menu).getByRole("link", { name: "Visão geral" }),
    ).not.toHaveAttribute("aria-current");
  });

  it("mostra quem está de plantão", () => {
    abrirEm("/avisos");
    expect(screen.getByText("Carla Mendes")).toBeInTheDocument();
    expect(screen.getByText("Plantão de hoje")).toBeInTheDocument();
  });

  it("sair volta para a tela de entrar", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.click(screen.getByRole("link", { name: "Sair do painel" }));
    expect(
      screen.getByRole("heading", { name: "Entrar no painel" }),
    ).toBeInTheDocument();
  });
});
